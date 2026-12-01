use crate::crypto::wy_eapi_params;
use crate::error::{LxError, LxResult};
use crate::http::HttpClient;
use crate::lyric::parse_lyric_bundle;
use crate::models::{
    format_play_time, format_size, LeaderboardBoard, LeaderboardDetail, LyricBundle, MusicMeta,
    MusicSource, MusicTrack, Quality, QualityOption, SearchResult, SongListDetail, SongListPage,
    SongListSummary, SongListTag,
};

pub fn leaderboard_boards() -> Vec<LeaderboardBoard> {
    let raw = [
        ("19723756", "飙升榜"),
        ("3779629", "新歌榜"),
        ("2884035", "原创榜"),
        ("3778678", "热歌榜"),
        ("991319590", "说唱榜"),
        ("71384707", "古典榜"),
        ("1978921795", "电音榜"),
        ("71385702", "ACG榜"),
        ("745956260", "韩语榜"),
        ("5059644681", "日语榜"),
        ("2809513713", "欧美热歌榜"),
        ("60198", "美国Billboard榜"),
        ("5059642708", "国风榜"),
        ("6723173524", "网络热歌榜"),
    ];
    raw.into_iter()
        .map(|(bid, name)| LeaderboardBoard {
            id: format!("wy__{bid}"),
            name: name.into(),
            bang_id: bid.into(),
            source: MusicSource::Wy,
        })
        .collect()
}

pub fn song_list_tags() -> Vec<SongListTag> {
    vec![
        SongListTag { id: "全部".into(), name: "全部".into(), category: "默认".into() },
        SongListTag { id: "华语".into(), name: "华语".into(), category: "语种".into() },
        SongListTag { id: "欧美".into(), name: "欧美".into(), category: "语种".into() },
        SongListTag { id: "日语".into(), name: "日语".into(), category: "语种".into() },
        SongListTag { id: "韩语".into(), name: "韩语".into(), category: "语种".into() },
        SongListTag { id: "粤语".into(), name: "粤语".into(), category: "语种".into() },
        SongListTag { id: "流行".into(), name: "流行".into(), category: "风格".into() },
        SongListTag { id: "摇滚".into(), name: "摇滚".into(), category: "风格".into() },
        SongListTag { id: "民谣".into(), name: "民谣".into(), category: "风格".into() },
        SongListTag { id: "电子".into(), name: "电子".into(), category: "风格".into() },
        SongListTag { id: "古风".into(), name: "古风".into(), category: "风格".into() },
        SongListTag { id: "ACG".into(), name: "ACG".into(), category: "风格".into() },
    ]
}

async fn eapi_post(
    http: &HttpClient,
    endpoint: &str,
    api_path: &str,
    payload: &serde_json::Value,
) -> LxResult<serde_json::Value> {
    let params = wy_eapi_params(api_path, payload)?;
    http.post_form(
        endpoint,
        &[("params", params.as_str())],
        Some(&[
            ("User-Agent", "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"),
            ("Origin", "https://music.163.com"),
            ("Referer", "https://music.163.com/"),
        ]),
    )
    .await
}

fn parse_wy_song(item: &serde_json::Value, privilege: Option<&serde_json::Value>) -> Option<MusicTrack> {
    let id_num = item.get("id").and_then(|v| v.as_u64())?;
    let song_id = id_num.to_string();
    let name = item.get("name").and_then(|v| v.as_str()).unwrap_or("").to_string();
    let singer = item
        .get("ar")
        .or_else(|| item.get("artists"))
        .and_then(|v| v.as_array())
        .map(|arr| {
            arr.iter()
                .filter_map(|a| a.get("name").and_then(|n| n.as_str()))
                .collect::<Vec<_>>()
                .join("、")
        })
        .unwrap_or_default();

    let album_name = item
        .pointer("/al/name")
        .or_else(|| item.pointer("/album/name"))
        .and_then(|v| v.as_str())
        .unwrap_or("")
        .to_string();
    let album_id = item
        .pointer("/al/id")
        .or_else(|| item.pointer("/album/id"))
        .and_then(|v| v.as_u64())
        .map(|n| n.to_string());
    let pic_url = item
        .pointer("/al/picUrl")
        .or_else(|| item.pointer("/album/picUrl"))
        .and_then(|v| v.as_str())
        .map(|s| s.to_string());

    let dt_ms = item
        .get("dt")
        .or_else(|| item.get("duration"))
        .and_then(|v| v.as_u64())
        .unwrap_or(0);
    let duration_secs = (dt_ms > 0).then(|| (dt_ms / 1000) as u32);

    let priv_obj = privilege.or_else(|| item.get("privilege"));
    let max_br = priv_obj
        .and_then(|p| p.get("maxbr"))
        .and_then(|v| v.as_u64())
        .unwrap_or(320000);
    let max_br_level = priv_obj
        .and_then(|p| p.get("maxBrLevel"))
        .and_then(|v| v.as_str())
        .unwrap_or("");

    let mut qualities = Vec::new();
    qualities.push(QualityOption {
        quality: Quality::Mp3_128,
        size: item.pointer("/l/size").and_then(|v| v.as_u64()).map(format_size),
        hash: None,
    });
    if max_br >= 320000 {
        qualities.push(QualityOption {
            quality: Quality::Mp3_320,
            size: item.pointer("/h/size").and_then(|v| v.as_u64()).map(format_size),
            hash: None,
        });
    }
    if max_br >= 999000 {
        qualities.push(QualityOption {
            quality: Quality::Flac,
            size: item.pointer("/sq/size").and_then(|v| v.as_u64()).map(format_size),
            hash: None,
        });
    }
    if max_br_level == "hires" {
        qualities.push(QualityOption {
            quality: Quality::Flac24Bit,
            size: item.pointer("/hr/size").and_then(|v| v.as_u64()).map(format_size),
            hash: None,
        });
    }

    Some(MusicTrack {
        id: format!("wy_{song_id}"),
        name,
        singer,
        source: MusicSource::Wy,
        interval: duration_secs.map(format_play_time),
        duration_secs,
        meta: MusicMeta {
            song_id,
            album_id,
            album_name,
            pic_url,
            qualities,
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
    let offset = limit * page.saturating_sub(1);
    let payload = serde_json::json!({
        "keyword": keyword,
        "needCorrect": "1",
        "channel": "typing",
        "offset": offset,
        "scene": "normal",
        "total": page == 1,
        "limit": limit
    });
    let body = eapi_post(
        http,
        "http://interface.music.163.com/eapi/batch",
        "/api/search/song/list/page",
        &payload,
    )
    .await?;

    let data = body.get("data").unwrap_or(&serde_json::Value::Null);
    let total = data.get("totalCount").and_then(|v| v.as_u64()).unwrap_or(0) as u32;
    let mut tracks = Vec::new();
    if let Some(resources) = data.get("resources").and_then(|v| v.as_array()) {
        for res in resources {
            if let Some(song) = res.pointer("/baseInfo/simpleSongData") {
                if let Some(t) = parse_wy_song(song, None) {
                    tracks.push(t);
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
        source: "wy".into(),
    })
}

pub async fn hot_search(http: &HttpClient) -> LxResult<Vec<String>> {
    let body = eapi_post(
        http,
        "https://interface3.music.163.com/eapi/search/hot/detail",
        "/api/search/hot/detail",
        &serde_json::json!({}),
    )
    .await?;
    let mut words = Vec::new();
    if let Some(arr) = body.get("data").and_then(|v| v.as_array()) {
        for item in arr {
            if let Some(w) = item.get("searchWord").and_then(|v| v.as_str()) {
                words.push(w.to_string());
            }
        }
    }
    Ok(words)
}

pub async fn leaderboard_detail(
    http: &HttpClient,
    bang_id: &str,
    page: u32,
    limit: u32,
) -> LxResult<LeaderboardDetail> {
    let detail = song_list_detail(http, bang_id, page, limit).await?;
    let board = leaderboard_boards()
        .into_iter()
        .find(|b| b.bang_id == bang_id)
        .unwrap_or(LeaderboardBoard {
            id: format!("wy__{bang_id}"),
            name: detail.info.name,
            bang_id: bang_id.into(),
            source: MusicSource::Wy,
        });
    Ok(LeaderboardDetail {
        board,
        tracks: detail.tracks,
        total: detail.total,
        page,
        limit,
    })
}

pub async fn song_list_page(
    http: &HttpClient,
    tag_id: &str,
    sort: &str,
    page: u32,
    limit: u32,
) -> LxResult<SongListPage> {
    let cat = if tag_id.is_empty() { "全部" } else { tag_id };
    let order = if sort == "new" { "new" } else { "hot" };
    let offset = limit * page.saturating_sub(1);
    let url = format!(
        "https://music.163.com/api/playlist/list?cat={}&order={order}&limit={limit}&offset={offset}",
        urlencoding::encode(cat)
    );
    let body = http
        .get_json(&url, Some(&[("Referer", "https://music.163.com/")]))
        .await?;
    let total = body.get("total").and_then(|v| v.as_u64()).unwrap_or(0) as u32;
    let mut lists = Vec::new();
    if let Some(arr) = body.get("playlists").and_then(|v| v.as_array()) {
        for item in arr {
            let id = item.get("id").and_then(|v| v.as_u64()).map(|n| n.to_string()).unwrap_or_default();
            if id.is_empty() {
                continue;
            }
            lists.push(SongListSummary {
                id,
                name: item.get("name").and_then(|v| v.as_str()).unwrap_or("").to_string(),
                author: item.pointer("/creator/nickname").and_then(|v| v.as_str()).unwrap_or("").to_string(),
                cover_url: item.get("coverImgUrl").and_then(|v| v.as_str()).map(|s| s.to_string()),
                play_count: item.get("playCount").and_then(|v| v.as_u64()).map(|n| format!("{:.1}万", n as f64 / 10000.0)),
                total: item.get("trackCount").and_then(|v| v.as_u64()).map(|n| n as u32),
                description: item.get("description").and_then(|v| v.as_str()).map(|s| s.to_string()),
                source: MusicSource::Wy,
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
    let payload = serde_json::json!({
        "id": list_id,
        "n": 1000,
        "s": 8
    });
    let body = eapi_post(
        http,
        "https://interface3.music.163.com/eapi/v6/playlist/detail",
        "/api/v6/playlist/detail",
        &payload,
    )
    .await?;

    let playlist = body
        .get("playlist")
        .ok_or_else(|| LxError::NotFound(format!("NetEase playlist {list_id} not found")))?;
    let privileges = body.get("privileges").and_then(|v| v.as_array());

    let mut all_tracks = Vec::new();
    if let Some(arr) = playlist.get("tracks").and_then(|v| v.as_array()) {
        for (i, item) in arr.iter().enumerate() {
            let priv_item = privileges.and_then(|p| p.get(i));
            if let Some(t) = parse_wy_song(item, priv_item) {
                all_tracks.push(t);
            }
        }
    }

    let total = all_tracks.len() as u32;
    let start = ((page.saturating_sub(1)) * limit) as usize;
    let end = (start + limit as usize).min(all_tracks.len());
    let paged_tracks = if start < all_tracks.len() {
        all_tracks[start..end].to_vec()
    } else {
        Vec::new()
    };

    let info = SongListSummary {
        id: list_id.into(),
        name: playlist.get("name").and_then(|v| v.as_str()).unwrap_or("网易云歌单").to_string(),
        author: playlist.pointer("/creator/nickname").and_then(|v| v.as_str()).unwrap_or("").to_string(),
        cover_url: playlist.get("coverImgUrl").and_then(|v| v.as_str()).map(|s| s.to_string()),
        play_count: playlist.get("playCount").and_then(|v| v.as_u64()).map(|n| format!("{:.1}万", n as f64 / 10000.0)),
        total: Some(total),
        description: playlist.get("description").and_then(|v| v.as_str()).map(|s| s.to_string()),
        source: MusicSource::Wy,
    };

    Ok(SongListDetail {
        info,
        tracks: paged_tracks,
        total,
        page,
        limit,
    })
}

pub async fn get_lyric(http: &HttpClient, song_id: &str) -> LxResult<LyricBundle> {
    let payload = serde_json::json!({
        "id": song_id,
        "cp": false,
        "tv": 0,
        "lv": 0,
        "rv": 0,
        "kv": 0,
        "yv": 0,
        "ytv": 0,
        "yrv": 0
    });
    let body = eapi_post(
        http,
        "https://interface3.music.163.com/eapi/song/lyric/v1",
        "/api/song/lyric/v1",
        &payload,
    )
    .await?;

    let lrc = body.pointer("/lrc/lyric").and_then(|v| v.as_str()).unwrap_or("");
    let tlrc = body.pointer("/tlyric/lyric").and_then(|v| v.as_str()).filter(|s| !s.is_empty());
    let rlrc = body.pointer("/romalrc/lyric").and_then(|v| v.as_str()).filter(|s| !s.is_empty());
    let yrc = body.pointer("/yrc/lyric").and_then(|v| v.as_str()).filter(|s| !s.is_empty());

    if lrc.is_empty() && yrc.is_none() {
        return Err(LxError::NotFound("NetEase lyric not found".into()));
    }
    Ok(parse_lyric_bundle(lrc, tlrc, rlrc, yrc))
}
