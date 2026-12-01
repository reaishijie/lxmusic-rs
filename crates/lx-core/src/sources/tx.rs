use crate::crypto::tx_zzc_sign;
use crate::error::{LxError, LxResult};
use crate::http::HttpClient;
use crate::lyric::parse_lyric_bundle;
use crate::models::{
    format_play_time, format_size, LeaderboardBoard, LeaderboardDetail, LyricBundle, MusicMeta,
    MusicSource, MusicTrack, Quality, QualityOption, SearchResult, SongListDetail, SongListPage,
    SongListSummary, SongListTag,
};
use base64::Engine;
use rand::Rng;

pub fn leaderboard_boards() -> Vec<LeaderboardBoard> {
    let raw = [
        ("4", "流行指数榜"),
        ("26", "热歌榜"),
        ("27", "新歌榜"),
        ("62", "飙升榜"),
        ("58", "说唱榜"),
        ("28", "网络歌曲榜"),
        ("5", "内地榜"),
        ("3", "欧美榜"),
        ("59", "香港地区榜"),
        ("61", "台湾地区榜"),
        ("16", "韩国榜"),
        ("17", "日本榜"),
        ("60", "抖快榜"),
        ("65", "国风热歌榜"),
    ];
    raw.into_iter()
        .map(|(bid, name)| LeaderboardBoard {
            id: format!("tx__{bid}"),
            name: name.into(),
            bang_id: bid.into(),
            source: MusicSource::Tx,
        })
        .collect()
}

pub fn song_list_tags() -> Vec<SongListTag> {
    vec![
        SongListTag { id: "10000000".into(), name: "全部".into(), category: "默认".into() },
        SongListTag { id: "165".into(), name: "国语".into(), category: "语种".into() },
        SongListTag { id: "166".into(), name: "英语".into(), category: "语种".into() },
        SongListTag { id: "167".into(), name: "韩语".into(), category: "语种".into() },
        SongListTag { id: "168".into(), name: "粤语".into(), category: "语种".into() },
        SongListTag { id: "169".into(), name: "日语".into(), category: "语种".into() },
        SongListTag { id: "6".into(), name: "流行".into(), category: "流派".into() },
        SongListTag { id: "15".into(), name: "轻音乐".into(), category: "流派".into() },
        SongListTag { id: "11".into(), name: "摇滚".into(), category: "流派".into() },
        SongListTag { id: "28".into(), name: "民谣".into(), category: "流派".into() },
        SongListTag { id: "24".into(), name: "电子".into(), category: "流派".into() },
    ]
}

fn generate_search_id() -> String {
    let mut rng = rand::thread_rng();
    let hex_part: String = (0..32)
        .map(|_| format!("{:X}", rng.gen_range(0..16)))
        .collect();
    let num: u32 = rng.gen_range(0..100000);
    format!("{hex_part}{num:05}")
}

async fn sign_request(http: &HttpClient, payload: &serde_json::Value) -> LxResult<serde_json::Value> {
    let text = serde_json::to_string(payload)?;
    let sign = tx_zzc_sign(&text);
    let url = format!("https://u.y.qq.com/cgi-bin/musics.fcg?sign={sign}");
    http.post_json(
        &url,
        payload,
        Some(&[("User-Agent", "QQMusic 14090508(android 12)")]),
    )
    .await
}

fn parse_tx_song(item: &serde_json::Value) -> Option<MusicTrack> {
    let mid = item.get("mid").and_then(|v| v.as_str())?;
    let file = item.get("file")?;
    let media_mid = file.get("media_mid").and_then(|v| v.as_str())?;
    if media_mid.is_empty() {
        return None;
    }

    let mut qualities = Vec::new();
    let add_q = |qs: &mut Vec<QualityOption>, key: &str, quality: Quality| {
        if let Some(sz) = file.get(key).and_then(|v| v.as_u64()).filter(|&n| n > 0) {
            qs.push(QualityOption {
                quality,
                size: Some(format_size(sz)),
                hash: None,
            });
        }
    };
    add_q(&mut qualities, "size_128mp3", Quality::Mp3_128);
    add_q(&mut qualities, "size_320mp3", Quality::Mp3_320);
    add_q(&mut qualities, "size_flac", Quality::Flac);
    add_q(&mut qualities, "size_hires", Quality::Flac24Bit);

    let singers = item
        .get("singer")
        .and_then(|v| v.as_array())
        .map(|arr| {
            arr.iter()
                .filter_map(|s| s.get("name").and_then(|n| n.as_str()))
                .collect::<Vec<_>>()
                .join("、")
        })
        .unwrap_or_default();

    let album_mid = item
        .pointer("/album/mid")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();
    let album_name = item
        .pointer("/album/name")
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();
    let pic_url = if !album_mid.is_empty() && album_mid != "空" {
        Some(format!(
            "https://y.gtimg.cn/music/photo_new/T002R500x500M000{album_mid}.jpg"
        ))
    } else {
        item.pointer("/singer/0/mid")
            .and_then(|v| v.as_str())
            .filter(|s| !s.is_empty())
            .map(|smid| format!("https://y.gtimg.cn/music/photo_new/T001R500x500M000{smid}.jpg"))
    };

    let duration_secs = item.get("interval").and_then(|v| v.as_u64()).map(|n| n as u32);
    let name = item
        .get("title")
        .or_else(|| item.get("name"))
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();

    Some(MusicTrack {
        id: format!("tx_{mid}"),
        name,
        singer: singers,
        source: MusicSource::Tx,
        interval: duration_secs.map(format_play_time),
        duration_secs,
        meta: MusicMeta {
            song_id: mid.to_string(),
            album_id: Some(album_mid.clone()),
            album_name,
            pic_url,
            qualities,
            str_media_mid: Some(media_mid.to_string()),
            album_mid: Some(album_mid),
            ..Default::default()
        },
    })
}

pub async fn search(
    http: &HttpClient,
    keyword: &str,
    page: u32,
    limit: u32,
) -> LxResult<SearchResult> {
    let payload = serde_json::json!({
        "comm": {
            "_channelid": "0",
            "_os_version": "6.2.9200-2",
            "ct": "19",
            "cv": "2151",
            "guid": "1F70E520B2EAA7D25E11760783C53CA9",
            "patch": "118",
            "psrf_access_token_expiresAt": 0,
            "psrf_qqaccess_token": "",
            "psrf_qqopenid": "",
            "psrf_qqunionid": "",
            "tmeAppID": "qqmusic",
            "tmeLoginType": 0,
            "uin": "0",
            "wid": "7223299733393904640"
        },
        "music.search.SearchCgiService": {
            "module": "music.search.SearchCgiService",
            "method": "DoSearchForQQMusicDesktop",
            "param": {
                "grp": 1,
                "num_per_page": limit,
                "page_num": page,
                "query": keyword,
                "remoteplace": "txt.newclient.top",
                "search_type": 0,
                "searchid": generate_search_id()
            }
        }
    });

    let body = sign_request(http, &payload).await?;
    let data = body
        .pointer("/music.search.SearchCgiService/data")
        .or_else(|| body.pointer("/req/data"))
        .ok_or_else(|| LxError::SourceApi {
            source_id: "tx".into(),
            message: "Empty search response".into(),
        })?;

    let total = data
        .pointer("/meta/sum")
        .and_then(|v| v.as_u64())
        .unwrap_or(0) as u32;
    let mut tracks = Vec::new();
    if let Some(arr) = data.pointer("/body/song/list").and_then(|v| v.as_array()) {
        for item in arr {
            if let Some(t) = parse_tx_song(item) {
                tracks.push(t);
            }
        }
    }

    let all_page = if limit > 0 { (total + limit - 1) / limit } else { 1 };
    Ok(SearchResult {
        tracks,
        total,
        page,
        limit,
        all_page,
        source: "tx".into(),
    })
}

pub async fn hot_search(http: &HttpClient) -> LxResult<Vec<String>> {
    let payload = serde_json::json!({
        "comm": { "ct": 24, "cv": 0 },
        "hotkey": {
            "module": "tencent_musicsoso_hotkey.HotkeyService",
            "method": "GetHotkeyForQQMusicMobile",
            "param": { "remoteplace": "txt.miniapp.wxada7aab80ba27074", "searchid": "1559616839293" }
        }
    });
    let body = http
        .post_json("https://u.y.qq.com/cgi-bin/musicu.fcg", &payload, None)
        .await?;
    let mut words = Vec::new();
    if let Some(arr) = body.pointer("/hotkey/data/vec_hotkey").and_then(|v| v.as_array()) {
        for item in arr {
            if let Some(w) = item.get("query").and_then(|v| v.as_str()) {
                words.push(w.to_string());
            }
        }
    }
    Ok(words)
}

pub async fn search_tips(http: &HttpClient, keyword: &str) -> LxResult<Vec<String>> {
    let encoded = urlencoding::encode(keyword);
    let url = format!("https://c.y.qq.com/splcloud/fcgi-bin/smartbox_new.fcg?is_xml=0&format=json&key={encoded}&loginUin=0&hostUin=0&platform=yqq&needNewCode=0");
    let body = http
        .get_json(&url, Some(&[("Referer", "https://y.qq.com/portal/player.html")]))
        .await?;
    let mut tips = Vec::new();
    if let Some(arr) = body.pointer("/data/song/itemlist").and_then(|v| v.as_array()) {
        for item in arr {
            let name = item.get("name").and_then(|v| v.as_str()).unwrap_or("");
            let singer = item.get("singer").and_then(|v| v.as_str()).unwrap_or("");
            if !name.is_empty() {
                tips.push(if singer.is_empty() {
                    name.to_string()
                } else {
                    format!("{name} - {singer}")
                });
            }
        }
    }
    Ok(tips)
}

pub async fn leaderboard_detail(
    http: &HttpClient,
    bang_id: &str,
    page: u32,
    limit: u32,
) -> LxResult<LeaderboardDetail> {
    let top_id: i64 = bang_id.parse().unwrap_or(26);
    let offset = page.saturating_sub(1) * limit;
    let payload = serde_json::json!({
        "toplist": {
            "module": "musicToplist.ToplistInfoServer",
            "method": "GetDetail",
            "param": {
                "topid": top_id,
                "num": limit,
                "offset": offset
            }
        },
        "comm": { "uin": 0, "format": "json", "ct": 20, "cv": 1859 }
    });
    let body = http
        .post_json("https://u.y.qq.com/cgi-bin/musicu.fcg", &payload, None)
        .await?;
    let data = body
        .pointer("/toplist/data")
        .unwrap_or(&serde_json::Value::Null);
    let total = data
        .pointer("/data/totalNum")
        .and_then(|v| v.as_u64())
        .unwrap_or(0) as u32;

    let mut tracks = Vec::new();
    if let Some(arr) = data.get("songInfoList").and_then(|v| v.as_array()) {
        for item in arr {
            if let Some(t) = parse_tx_song(item) {
                tracks.push(t);
            }
        }
    }

    let board = leaderboard_boards()
        .into_iter()
        .find(|b| b.bang_id == bang_id)
        .unwrap_or(LeaderboardBoard {
            id: format!("tx__{bang_id}"),
            name: "QQ音乐榜单".into(),
            bang_id: bang_id.into(),
            source: MusicSource::Tx,
        });
    Ok(LeaderboardDetail { board, tracks, total, page, limit })
}

pub async fn song_list_page(
    http: &HttpClient,
    tag_id: &str,
    sort: &str,
    page: u32,
    limit: u32,
) -> LxResult<SongListPage> {
    let category_id: i64 = tag_id.parse().unwrap_or(10000000);
    let sort_id = if sort == "new" { 2 } else { 5 };
    let sin = page.saturating_sub(1) * limit;
    let ein = sin + limit - 1;
    let url = format!(
        "https://c.y.qq.com/splcloud/fcgi-bin/fcg_get_diss_by_tag.fcg?picmid=1&rnd=0.5&g_tk=5381&loginUin=0&hostUin=0&format=json&inCharset=utf8&outCharset=utf-8&notice=0&platform=yqq.json&needNewCode=0&categoryId={category_id}&sortId={sort_id}&sin={sin}&ein={ein}"
    );
    let body = http
        .get_json(&url, Some(&[("Referer", "https://y.qq.com/portal/playlist.html")]))
        .await?;
    let data = body.get("data").unwrap_or(&serde_json::Value::Null);
    let total = data.get("sum").and_then(|v| v.as_u64()).unwrap_or(0) as u32;

    let mut lists = Vec::new();
    if let Some(arr) = data.get("list").and_then(|v| v.as_array()) {
        for item in arr {
            let id = item.get("dissid").and_then(|v| v.as_str()).unwrap_or("").to_string();
            if id.is_empty() {
                continue;
            }
            lists.push(SongListSummary {
                id,
                name: item.get("dissname").and_then(|v| v.as_str()).unwrap_or("").to_string(),
                author: item.pointer("/creator/name").and_then(|v| v.as_str()).unwrap_or("").to_string(),
                cover_url: item.get("imgurl").and_then(|v| v.as_str()).map(|s| s.to_string()),
                play_count: item.get("listennum").and_then(|v| v.as_u64()).map(|n| format!("{:.1}万", n as f64 / 10000.0)),
                total: None,
                description: item.get("introduction").and_then(|v| v.as_str()).map(|s| s.to_string()),
                source: MusicSource::Tx,
            });
        }
    }
    Ok(SongListPage { lists, total, page, limit })
}

pub async fn song_list_detail(
    http: &HttpClient,
    list_id: &str,
    page: u32,
    limit: u32,
) -> LxResult<SongListDetail> {
    let disstid: i64 = list_id.parse().unwrap_or(0);
    let offset = page.saturating_sub(1) * limit;
    let payload = serde_json::json!({
        "comm": { "ct": 24, "cv": 0 },
        "req_0": {
            "module": "srf_diss_info.DissInfoServer",
            "method": "CgiGetDiss",
            "param": {
                "disstid": disstid,
                "onlysonglist": 0,
                "song_begin": offset,
                "song_num": limit
            }
        }
    });
    let body = http
        .post_json("https://u.y.qq.com/cgi-bin/musicu.fcg", &payload, None)
        .await?;
    let data = body.pointer("/req_0/data").unwrap_or(&serde_json::Value::Null);
    let dirinfo = data.get("dirinfo").unwrap_or(&serde_json::Value::Null);
    let total = dirinfo.get("songnum").and_then(|v| v.as_u64()).unwrap_or(0) as u32;

    let info = SongListSummary {
        id: list_id.into(),
        name: dirinfo.get("title").and_then(|v| v.as_str()).unwrap_or("QQ音乐歌单").to_string(),
        author: dirinfo.pointer("/creator/nick").and_then(|v| v.as_str()).unwrap_or("").to_string(),
        cover_url: dirinfo.get("picurl").and_then(|v| v.as_str()).map(|s| s.to_string()),
        play_count: dirinfo.get("listennum").and_then(|v| v.as_u64()).map(|n| format!("{:.1}万", n as f64 / 10000.0)),
        total: Some(total),
        description: dirinfo.get("desc").and_then(|v| v.as_str()).map(|s| s.to_string()),
        source: MusicSource::Tx,
    };

    let mut tracks = Vec::new();
    if let Some(arr) = data.get("songlist").and_then(|v| v.as_array()) {
        for item in arr {
            if let Some(t) = parse_tx_song(item) {
                tracks.push(t);
            }
        }
    }

    Ok(SongListDetail { info, tracks, total, page, limit })
}

pub async fn get_lyric(http: &HttpClient, song_mid: &str) -> LxResult<LyricBundle> {
    let url = format!(
        "https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg?songmid={song_mid}&g_tk=5381&loginUin=0&hostUin=0&format=json&inCharset=utf8&outCharset=utf-8&platform=yqq"
    );
    let body = http
        .get_json(&url, Some(&[("Referer", "https://y.qq.com/portal/player.html")]))
        .await?;
    let decode_b64 = |key: &str| -> Option<String> {
        let s = body.get(key).and_then(|v| v.as_str())?;
        if s.is_empty() {
            return None;
        }
        base64::engine::general_purpose::STANDARD
            .decode(s)
            .ok()
            .map(|b| String::from_utf8_lossy(&b).to_string())
    };
    let raw_lrc = decode_b64("lyric").ok_or_else(|| LxError::NotFound("TX lyric not found".into()))?;
    let raw_tlrc = decode_b64("trans");
    Ok(parse_lyric_bundle(&raw_lrc, raw_tlrc.as_deref(), None, None))
}
