use crate::crypto::mg_signature;
use crate::error::{LxError, LxResult};
use crate::http::HttpClient;
use crate::lyric::parse_lyric_bundle;
use crate::models::{
    format_play_time, format_size, LeaderboardBoard, LeaderboardDetail, LyricBundle, MusicMeta,
    MusicSource, MusicTrack, Quality, QualityOption, SearchResult, SongListDetail, SongListPage,
    SongListSummary, SongListTag,
};
use chrono::Utc;

pub fn leaderboard_boards() -> Vec<LeaderboardBoard> {
    let raw = [
        ("27553319", "尖叫新歌榜"),
        ("27186466", "尖叫热歌榜"),
        ("27553408", "尖叫原创榜"),
        ("23189800", "港台榜"),
        ("23189399", "内地榜"),
        ("19190036", "欧美榜"),
        ("23189813", "日韩榜"),
        ("23190126", "彩铃榜"),
        ("15140045", "KTV榜"),
        ("15140034", "网络榜"),
    ];
    raw.into_iter()
        .map(|(bid, name)| LeaderboardBoard {
            id: format!("mg__{bid}"),
            name: name.into(),
            bang_id: bid.into(),
            source: MusicSource::Mg,
        })
        .collect()
}

pub fn song_list_tags() -> Vec<SongListTag> {
    vec![
        SongListTag { id: "".into(), name: "全部".into(), category: "默认".into() },
        SongListTag { id: "1000001635".into(), name: "华语".into(), category: "语种".into() },
        SongListTag { id: "1000001636".into(), name: "欧美".into(), category: "语种".into() },
        SongListTag { id: "1000001637".into(), name: "日韩".into(), category: "语种".into() },
        SongListTag { id: "1000001638".into(), name: "粤语".into(), category: "语种".into() },
        SongListTag { id: "1000001675".into(), name: "流行".into(), category: "风格".into() },
        SongListTag { id: "1000001677".into(), name: "民谣".into(), category: "风格".into() },
        SongListTag { id: "1000001678".into(), name: "古风".into(), category: "风格".into() },
    ]
}

fn parse_mg_song(item: &serde_json::Value) -> Option<MusicTrack> {
    let copyright_id = item.get("copyrightId").and_then(|v| v.as_str())?;
    let song_id = item
        .get("songId")
        .or_else(|| item.get("id"))
        .and_then(|v| v.as_str())
        .unwrap_or(copyright_id)
        .to_string();

    let name = item.get("name").and_then(|v| v.as_str()).unwrap_or("").to_string();
    let singer = item
        .get("singerList")
        .or_else(|| item.get("singers"))
        .and_then(|v| v.as_array())
        .map(|arr| {
            arr.iter()
                .filter_map(|s| s.get("name").and_then(|n| n.as_str()))
                .collect::<Vec<_>>()
                .join("、")
        })
        .unwrap_or_default();

    let mut qualities = Vec::new();
    if let Some(formats) = item
        .get("audioFormats")
        .or_else(|| item.get("newRateFormats"))
        .and_then(|v| v.as_array())
    {
        for fmt in formats {
            let ftype = fmt.get("formatType").and_then(|v| v.as_str()).unwrap_or("");
            let size_bytes = fmt
                .get("asize")
                .or_else(|| fmt.get("size"))
                .or_else(|| fmt.get("androidSize"))
                .and_then(|v| v.as_u64().or_else(|| v.as_str().and_then(|s| s.parse().ok())))
                .unwrap_or(0);
            let q = match ftype {
                "PQ" => Some(Quality::Mp3_128),
                "HQ" => Some(Quality::Mp3_320),
                "SQ" => Some(Quality::Flac),
                "ZQ" | "ZQ24" => Some(Quality::Flac24Bit),
                _ => None,
            };
            if let Some(quality) = q {
                if !qualities.iter().any(|x: &QualityOption| x.quality == quality) {
                    qualities.push(QualityOption {
                        quality,
                        size: (size_bytes > 0).then(|| format_size(size_bytes)),
                        hash: None,
                    });
                }
            }
        }
    }

    let duration_secs = item
        .get("duration")
        .and_then(|v| v.as_u64())
        .map(|n| n as u32);
    let pic_url = item
        .get("img3")
        .or_else(|| item.get("img2"))
        .or_else(|| item.get("img1"))
        .and_then(|v| v.as_str())
        .filter(|s| !s.is_empty())
        .map(|s| {
            if s.starts_with("http") {
                s.to_string()
            } else {
                format!("https://d.musicapp.migu.cn{s}")
            }
        });

    let album_name = item.get("album").and_then(|v| v.as_str()).unwrap_or("").to_string();
    let album_id = item.get("albumId").and_then(|v| v.as_str()).map(|s| s.to_string());
    let lrc_url = item
        .get("lyricUrl")
        .or_else(|| item.get("lrcUrl"))
        .and_then(|v| v.as_str())
        .map(|s| s.to_string());

    Some(MusicTrack {
        id: format!("mg_{copyright_id}"),
        name,
        singer,
        source: MusicSource::Mg,
        interval: duration_secs.map(format_play_time),
        duration_secs,
        meta: MusicMeta {
            song_id,
            album_id,
            album_name,
            pic_url,
            qualities,
            copyright_id: Some(copyright_id.to_string()),
            lrc_url,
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
    let time_ms = Utc::now().timestamp_millis().to_string();
    let (sign, device_id) = mg_signature(&time_ms, keyword);
    let encoded = urlencoding::encode(keyword);
    let url = format!(
        "https://jadeite.migu.cn/music_search/v3/search/searchAll?isCorrect=0&isCopyright=1&searchSwitch=%7B%22song%22%3A1%2C%22album%22%3A0%2C%22singer%22%3A0%2C%22tagSong%22%3A1%2C%22mvSong%22%3A0%2C%22bestShow%22%3A1%2C%22songlist%22%3A0%2C%22lyricSong%22%3A0%7D&pageSize={limit}&text={encoded}&pageNo={page}&sort=0&sid=USS"
    );
    let body = http
        .get_json(
            &url,
            Some(&[
                ("uiVersion", "A_music_3.6.1"),
                ("deviceId", device_id),
                ("timestamp", &time_ms),
                ("sign", &sign),
                ("channel", "0146921"),
                ("User-Agent", "Mozilla/5.0 (Linux; U; Android 11.0.0; zh-cn; MI 11 Build/OPR1.170623.032) AppleWebKit/534.30 (KHTML, like Gecko) Version/4.0 Mobile Safari/534.30"),
            ]),
        )
        .await?;

    let song_data = body
        .pointer("/songResultData")
        .unwrap_or(&serde_json::Value::Null);
    let total = song_data
        .get("totalCount")
        .and_then(|v| v.as_u64().or_else(|| v.as_str().and_then(|s| s.parse().ok())))
        .unwrap_or(0) as u32;

    let mut tracks = Vec::new();
    if let Some(arr) = song_data.get("resultList").and_then(|v| v.as_array()) {
        for group in arr {
            if let Some(sub_arr) = group.as_array() {
                for item in sub_arr {
                    if let Some(t) = parse_mg_song(item) {
                        tracks.push(t);
                    }
                }
            } else if let Some(t) = parse_mg_song(group) {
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
        source: "mg".into(),
    })
}

pub async fn leaderboard_detail(
    http: &HttpClient,
    bang_id: &str,
    page: u32,
    limit: u32,
) -> LxResult<LeaderboardDetail> {
    let url = format!(
        "https://app.c.nf.migu.cn/MIGUM2.0/v1.0/content/querycontentbyId.do?columnId={bang_id}&needAll=0"
    );
    let body = http.get_json(&url, None).await?;
    let mut tracks = Vec::new();
    if let Some(arr) = body.pointer("/columnInfo/contents").and_then(|v| v.as_array()) {
        for item in arr {
            if let Some(obj) = item.get("objectInfo") {
                if let Some(t) = parse_mg_song(obj) {
                    tracks.push(t);
                }
            }
        }
    }
    let total = tracks.len() as u32;
    let board = leaderboard_boards()
        .into_iter()
        .find(|b| b.bang_id == bang_id)
        .unwrap_or(LeaderboardBoard {
            id: format!("mg__{bang_id}"),
            name: "咪咕榜单".into(),
            bang_id: bang_id.into(),
            source: MusicSource::Mg,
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
    let sort_val = if sort == "new" { "15127272" } else { "15127315" };
    let url = if tag_id.is_empty() {
        format!("https://app.c.nf.migu.cn/MIGUM3.0/v1.0/template/musiclistplaza-listbytype?pageNumber={page}&pageSize={limit}&templateVersion=1&type={sort_val}")
    } else {
        format!("https://app.c.nf.migu.cn/MIGUM3.0/v1.0/template/musiclistplaza-listbytag?pageNumber={page}&pageSize={limit}&tagId={tag_id}&templateVersion=1")
    };
    let body = http.get_json(&url, None).await?;
    let mut lists = Vec::new();
    if let Some(arr) = body.pointer("/data/contentItemList/0/itemList").and_then(|v| v.as_array()) {
        for item in arr {
            let id = item.get("actionUrl").and_then(|v| v.as_str()).and_then(|u| u.split("id=").nth(1)).map(|s| s.split('&').next().unwrap_or(s).to_string()).unwrap_or_default();
            if id.is_empty() {
                continue;
            }
            lists.push(SongListSummary {
                id,
                name: item.get("title").and_then(|v| v.as_str()).unwrap_or("").to_string(),
                author: item.get("subTitle").and_then(|v| v.as_str()).unwrap_or("").to_string(),
                cover_url: item.get("imageUrl").and_then(|v| v.as_str()).map(|s| s.to_string()),
                play_count: None,
                total: None,
                description: None,
                source: MusicSource::Mg,
            });
        }
    }
    let total = lists.len() as u32;
    Ok(SongListPage { lists, total, page, limit })
}

pub async fn song_list_detail(
    http: &HttpClient,
    list_id: &str,
    page: u32,
    limit: u32,
) -> LxResult<SongListDetail> {
    let url = format!(
        "https://app.c.nf.migu.cn/MIGUM3.0/resource/playlist/song/v2.0?pageNo={page}&pageSize={limit}&playlistId={list_id}"
    );
    let body = http.get_json(&url, None).await?;
    let total = body.pointer("/data/totalCount").and_then(|v| v.as_u64()).unwrap_or(0) as u32;
    let mut tracks = Vec::new();
    if let Some(arr) = body.pointer("/data/songList").and_then(|v| v.as_array()) {
        for item in arr {
            if let Some(t) = parse_mg_song(item) {
                tracks.push(t);
            }
        }
    }
    let info = SongListSummary {
        id: list_id.into(),
        name: format!("咪咕歌单 {list_id}"),
        author: String::new(),
        cover_url: None,
        play_count: None,
        total: Some(total),
        description: None,
        source: MusicSource::Mg,
    };
    Ok(SongListDetail { info, tracks, total, page, limit })
}

pub async fn get_lyric(http: &HttpClient, lrc_url: Option<&str>) -> LxResult<LyricBundle> {
    let url = lrc_url
        .filter(|u| !u.is_empty())
        .ok_or_else(|| LxError::NotFound("Migu lyric URL missing".into()))?;
    let raw = http.get_text(url, None).await?;
    if raw.trim().is_empty() {
        return Err(LxError::NotFound("Migu lyric empty".into()));
    }
    Ok(parse_lyric_bundle(&raw, None, None, None))
}
