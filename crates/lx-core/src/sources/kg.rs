use crate::error::{LxError, LxResult};
use crate::http::HttpClient;
use crate::lyric::parse_lyric_bundle;
use crate::models::{
    decode_html_name, format_play_time, format_size, LeaderboardBoard, LeaderboardDetail,
    LyricBundle, MusicMeta, MusicSource, MusicTrack, Quality, QualityOption, SearchResult,
    SongListDetail, SongListPage, SongListSummary, SongListTag,
};
use base64::Engine;
use std::collections::HashSet;

pub fn leaderboard_boards() -> Vec<LeaderboardBoard> {
    let raw = [
        ("6666", "酷狗飙升榜"),
        ("8888", "酷狗TOP500"),
        ("59703", "蜂鸟流行音乐榜"),
        ("52144", "抖音热歌榜"),
        ("52767", "快手热歌榜"),
        ("24971", "DJ热歌榜"),
        ("23784", "网络红歌榜"),
        ("44412", "酷狗说唱榜"),
        ("31308", "内地榜"),
        ("31310", "欧美榜"),
        ("31311", "韩国榜"),
        ("31312", "日本榜"),
    ];
    raw.into_iter()
        .map(|(bid, name)| LeaderboardBoard {
            id: format!("kg__{bid}"),
            name: name.into(),
            bang_id: bid.into(),
            source: MusicSource::Kg,
        })
        .collect()
}

pub fn song_list_tags() -> Vec<SongListTag> {
    vec![
        SongListTag { id: "".into(), name: "全部".into(), category: "默认".into() },
        SongListTag { id: "84".into(), name: "华语".into(), category: "语种".into() },
        SongListTag { id: "28".into(), name: "欧美".into(), category: "语种".into() },
        SongListTag { id: "29".into(), name: "韩国".into(), category: "语种".into() },
        SongListTag { id: "30".into(), name: "日本".into(), category: "语种".into() },
        SongListTag { id: "11".into(), name: "粤语".into(), category: "语种".into() },
        SongListTag { id: "9".into(), name: "流行".into(), category: "风格".into() },
        SongListTag { id: "27".into(), name: "电子".into(), category: "风格".into() },
        SongListTag { id: "33".into(), name: "古风".into(), category: "风格".into() },
    ]
}

fn parse_kg_item(item: &serde_json::Value) -> Option<MusicTrack> {
    let hash = item.get("FileHash").and_then(|v| v.as_str())?;
    let audio_id = item
        .get("Audioid")
        .and_then(|v| v.as_u64().map(|n| n.to_string()).or_else(|| v.as_str().map(|s| s.to_string())))
        .unwrap_or_else(|| hash.to_string());

    let ori_name = item.get("OriSongName").and_then(|v| v.as_str()).unwrap_or("");
    let suffix = item.get("Suffix").and_then(|v| v.as_str()).unwrap_or("");
    let name = decode_html_name(&if suffix.is_empty() {
        ori_name.to_string()
    } else {
        format!("{ori_name} {suffix}")
    });

    let singer = if let Some(singers) = item.get("Singers").and_then(|v| v.as_array()) {
        singers
            .iter()
            .filter_map(|s| s.get("name").and_then(|n| n.as_str()))
            .collect::<Vec<_>>()
            .join("、")
    } else {
        item.get("SingerName").and_then(|v| v.as_str()).unwrap_or("").to_string()
    };

    let mut qualities = Vec::new();
    let push_q = |qs: &mut Vec<QualityOption>, size_key: &str, hash_key: &str, quality: Quality| {
        let size_bytes = item.get(size_key).and_then(|v| v.as_u64()).unwrap_or(0);
        if size_bytes > 0 {
            let qhash = item.get(hash_key).and_then(|v| v.as_str()).map(|s| s.to_string());
            qs.push(QualityOption {
                quality,
                size: Some(format_size(size_bytes)),
                hash: qhash,
            });
        }
    };
    push_q(&mut qualities, "FileSize", "FileHash", Quality::Mp3_128);
    push_q(&mut qualities, "HQFileSize", "HQFileHash", Quality::Mp3_320);
    push_q(&mut qualities, "SQFileSize", "SQFileHash", Quality::Flac);
    push_q(&mut qualities, "ResFileSize", "ResFileHash", Quality::Flac24Bit);

    let duration_secs = item.get("Duration").and_then(|v| v.as_u64()).map(|n| n as u32);
    let album_name = decode_html_name(item.get("AlbumName").and_then(|v| v.as_str()).unwrap_or(""));
    let album_id = item.get("AlbumID").and_then(|v| v.as_str()).map(|s| s.to_string());
    let album_audio_id = item
        .get("MixSongID")
        .and_then(|v| v.as_u64().map(|n| n.to_string()).or_else(|| v.as_str().map(|s| s.to_string())));

    Some(MusicTrack {
        id: format!("kg_{audio_id}_{hash}"),
        name,
        singer: decode_html_name(&singer),
        source: MusicSource::Kg,
        interval: duration_secs.map(format_play_time),
        duration_secs,
        meta: MusicMeta {
            song_id: audio_id,
            album_id,
            album_name,
            pic_url: None,
            qualities,
            hash: Some(hash.to_string()),
            album_audio_id,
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
    let encoded = urlencoding::encode(keyword);
    let url = format!(
        "http://songsearch.kugou.com/song_search_v2?platform=AndroidFilter&iscorrection=1&keyword={encoded}&hifiquality=0&pagesize={limit}&PrivilegeFilter=0&page={page}"
    );
    let body = http.get_json(&url, None).await?;
    let data = body.get("data").unwrap_or(&serde_json::Value::Null);
    let total = data.get("total").and_then(|v| v.as_u64()).unwrap_or(0) as u32;

    let mut seen = HashSet::new();
    let mut tracks = Vec::new();
    if let Some(lists) = data.get("lists").and_then(|v| v.as_array()) {
        for item in lists {
            if let Some(t) = parse_kg_item(item) {
                if seen.insert(t.id.clone()) {
                    tracks.push(t);
                }
            }
            if let Some(grp) = item.get("Grp").and_then(|v| v.as_array()) {
                for child in grp {
                    if let Some(t) = parse_kg_item(child) {
                        if seen.insert(t.id.clone()) {
                            tracks.push(t);
                        }
                    }
                }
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
        source: "kg".into(),
    })
}

pub async fn hot_search(http: &HttpClient) -> LxResult<Vec<String>> {
    let url = "http://gateway.kugou.com/api/v3/search/hot_tab?signature=ee44edb9d715567142663059a563727b&appid=1005&clientver=10261&plat=0";
    let body = http.get_json(url, Some(&[("dfid", "1ssiv93oVqMp27IJf22h5P11"), ("mid", "156798703528610303473757548878786007104")])).await?;
    let mut words = Vec::new();
    if let Some(list) = body.pointer("/data/list").and_then(|v| v.as_array()) {
        for group in list {
            if let Some(kws) = group.get("keywords").and_then(|v| v.as_array()) {
                for kw in kws {
                    if let Some(w) = kw.get("keyword").and_then(|v| v.as_str()) {
                        words.push(w.to_string());
                    }
                }
            }
        }
    }
    Ok(words)
}

pub async fn search_tips(http: &HttpClient, keyword: &str) -> LxResult<Vec<String>> {
    let encoded = urlencoding::encode(keyword);
    let url = format!("http://searchtip.kugou.com/getSearchTip?MusicTipCount=10&keyword={encoded}");
    let body = http.get_json(&url, None).await?;
    let mut tips = Vec::new();
    if let Some(arr) = body.get("data").and_then(|v| v.as_array()) {
        for group in arr {
            if let Some(records) = group.get("RecordDatas").and_then(|v| v.as_array()) {
                for rec in records {
                    if let Some(hint) = rec.get("HintInfo").and_then(|v| v.as_str()) {
                        tips.push(hint.to_string());
                    }
                }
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
    let url = format!(
        "http://mobilecdnbj.kugou.com/api/v3/rank/song?version=9108&ranktype=1&plat=0&pagesize={limit}&area_code=1&page={page}&rankid={bang_id}&with_res_tag=0"
    );
    let body = http.get_json(&url, None).await?;
    let data = body.get("data").unwrap_or(&serde_json::Value::Null);
    let total = data.get("total").and_then(|v| v.as_u64()).unwrap_or(0) as u32;

    let mut tracks = Vec::new();
    if let Some(arr) = data.get("info").and_then(|v| v.as_array()) {
        for item in arr {
            let Some(hash) = item.get("hash").and_then(|v| v.as_str()) else {
                continue;
            };
            let filename = item.get("filename").and_then(|v| v.as_str()).unwrap_or("");
            let (singer, name) = match filename.split_once(" - ") {
                Some((s, n)) => (s.trim().to_string(), n.trim().to_string()),
                None => (String::new(), filename.to_string()),
            };
            let duration_secs = item.get("duration").and_then(|v| v.as_u64()).map(|n| n as u32);
            let mut qualities = Vec::new();
            if let Some(sz) = item.get("filesize").and_then(|v| v.as_u64()).filter(|&n| n > 0) {
                qualities.push(QualityOption { quality: Quality::Mp3_128, size: Some(format_size(sz)), hash: Some(hash.to_string()) });
            }
            if let Some(h) = item.get("320hash").and_then(|v| v.as_str()).filter(|s| !s.is_empty()) {
                let sz = item.get("320filesize").and_then(|v| v.as_u64()).unwrap_or(0);
                qualities.push(QualityOption { quality: Quality::Mp3_320, size: (sz > 0).then(|| format_size(sz)), hash: Some(h.to_string()) });
            }
            if let Some(h) = item.get("sqhash").and_then(|v| v.as_str()).filter(|s| !s.is_empty()) {
                let sz = item.get("sqfilesize").and_then(|v| v.as_u64()).unwrap_or(0);
                qualities.push(QualityOption { quality: Quality::Flac, size: (sz > 0).then(|| format_size(sz)), hash: Some(h.to_string()) });
            }
            let audio_id = item.get("audio_id").and_then(|v| v.as_u64()).map(|n| n.to_string()).unwrap_or_else(|| hash.to_string());
            tracks.push(MusicTrack {
                id: format!("kg_{audio_id}_{hash}"),
                name: decode_html_name(&name),
                singer: decode_html_name(&singer),
                source: MusicSource::Kg,
                interval: duration_secs.map(format_play_time),
                duration_secs,
                meta: MusicMeta {
                    song_id: audio_id,
                    album_id: item.get("album_id").and_then(|v| v.as_str()).map(|s| s.to_string()),
                    album_name: decode_html_name(item.get("remark").and_then(|v| v.as_str()).unwrap_or("")),
                    pic_url: None,
                    qualities,
                    hash: Some(hash.to_string()),
                    album_audio_id: item.get("album_audio_id").and_then(|v| v.as_u64()).map(|n| n.to_string()),
                    ..Default::default()
                },
            });
        }
    }

    let board = leaderboard_boards()
        .into_iter()
        .find(|b| b.bang_id == bang_id)
        .unwrap_or(LeaderboardBoard {
            id: format!("kg__{bang_id}"),
            name: "酷狗榜单".into(),
            bang_id: bang_id.into(),
            source: MusicSource::Kg,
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
    let sort_id = if sort == "new" { 6 } else { 5 };
    let url = format!(
        "http://mobilecdnbj.kugou.com/api/v3/category/special?plat=0&sort={sort_id}&categoryid={tag_id}&page={page}&pagesize={limit}&ugc=1"
    );
    let body = http.get_json(&url, None).await?;
    let data = body.get("data").unwrap_or(&serde_json::Value::Null);
    let total = data.get("total").and_then(|v| v.as_u64()).unwrap_or(0) as u32;
    let mut lists = Vec::new();
    if let Some(arr) = data.get("info").and_then(|v| v.as_array()) {
        for item in arr {
            let id = item
                .get("specialid")
                .and_then(|v| v.as_u64().map(|n| n.to_string()))
                .unwrap_or_default();
            if id.is_empty() {
                continue;
            }
            let cover = item
                .get("imgurl")
                .and_then(|v| v.as_str())
                .map(|s| s.replace("{size}", "400"));
            lists.push(SongListSummary {
                id,
                name: decode_html_name(item.get("specialname").and_then(|v| v.as_str()).unwrap_or("")),
                author: decode_html_name(item.get("nickname").and_then(|v| v.as_str()).unwrap_or("")),
                cover_url: cover,
                play_count: item.get("playcount").and_then(|v| v.as_u64()).map(|n| format!("{:.1}万", n as f64 / 10000.0)),
                total: item.get("songcount").and_then(|v| v.as_u64()).map(|n| n as u32),
                description: item.get("intro").and_then(|v| v.as_str()).map(decode_html_name),
                source: MusicSource::Kg,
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
    let url = format!(
        "http://mobilecdnbj.kugou.com/api/v3/special/song?specialid={list_id}&page={page}&pagesize={limit}&plat=0&version=9108"
    );
    let body = http.get_json(&url, None).await?;
    let data = body.get("data").unwrap_or(&serde_json::Value::Null);
    let total = data.get("total").and_then(|v| v.as_u64()).unwrap_or(0) as u32;

    let mut tracks = Vec::new();
    if let Some(arr) = data.get("info").and_then(|v| v.as_array()) {
        for item in arr {
            let Some(hash) = item.get("hash").and_then(|v| v.as_str()) else {
                continue;
            };
            let filename = item.get("filename").and_then(|v| v.as_str()).unwrap_or("");
            let (singer, name) = match filename.split_once(" - ") {
                Some((s, n)) => (s.trim().to_string(), n.trim().to_string()),
                None => (String::new(), filename.to_string()),
            };
            let duration_secs = item.get("duration").and_then(|v| v.as_u64()).map(|n| n as u32);
            let audio_id = item.get("audio_id").and_then(|v| v.as_u64()).map(|n| n.to_string()).unwrap_or_else(|| hash.to_string());
            tracks.push(MusicTrack {
                id: format!("kg_{audio_id}_{hash}"),
                name: decode_html_name(&name),
                singer: decode_html_name(&singer),
                source: MusicSource::Kg,
                interval: duration_secs.map(format_play_time),
                duration_secs,
                meta: MusicMeta {
                    song_id: audio_id,
                    album_id: item.get("album_id").and_then(|v| v.as_str()).map(|s| s.to_string()),
                    album_name: String::new(),
                    pic_url: None,
                    qualities: vec![
                        QualityOption { quality: Quality::Mp3_128, size: None, hash: Some(hash.to_string()) },
                        QualityOption { quality: Quality::Mp3_320, size: None, hash: item.get("320hash").and_then(|v| v.as_str()).map(|s| s.to_string()) },
                    ],
                    hash: Some(hash.to_string()),
                    ..Default::default()
                },
            });
        }
    }

    let info = SongListSummary {
        id: list_id.into(),
        name: format!("酷狗歌单 {list_id}"),
        author: String::new(),
        cover_url: None,
        play_count: None,
        total: Some(total),
        description: None,
        source: MusicSource::Kg,
    };
    Ok(SongListDetail { info, tracks, total, page, limit })
}

pub async fn get_lyric(http: &HttpClient, hash: &str, name: &str, duration_ms: u64) -> LxResult<LyricBundle> {
    let encoded_name = urlencoding::encode(name);
    let search_url = format!(
        "http://lyrics.kugou.com/search?ver=1&man=yes&client=pc&keyword={encoded_name}&hash={hash}&duration={duration_ms}"
    );
    let body = http.get_json(&search_url, None).await?;
    let candidate = body
        .get("candidates")
        .and_then(|v| v.as_array())
        .and_then(|arr| arr.first())
        .ok_or_else(|| LxError::NotFound("Kugou lyric candidate not found".into()))?;
    let id = candidate.get("id").and_then(|v| v.as_str()).unwrap_or("");
    let accesskey = candidate.get("accesskey").and_then(|v| v.as_str()).unwrap_or("");

    let dl_url = format!(
        "http://lyrics.kugou.com/download?ver=1&client=pc&id={id}&accesskey={accesskey}&fmt=lrc&charset=utf8"
    );
    let dl_body = http.get_json(&dl_url, None).await?;
    let content_b64 = dl_body
        .get("content")
        .and_then(|v| v.as_str())
        .ok_or_else(|| LxError::NotFound("Kugou lyric content empty".into()))?;
    let decoded = base64::engine::general_purpose::STANDARD
        .decode(content_b64)
        .map_err(|e| LxError::Crypto(format!("Kugou lyric base64: {e}")))?;
    let raw = String::from_utf8_lossy(&decoded).to_string();
    Ok(parse_lyric_bundle(&raw, None, None, None))
}
