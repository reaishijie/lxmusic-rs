use crate::error::{LxError, LxResult};
use crate::http::HttpClient;
use crate::lyric::parse_lyric_bundle;
use crate::models::{
    decode_html_name, format_play_time, LeaderboardBoard, LeaderboardDetail, LyricBundle,
    MusicMeta, MusicSource, MusicTrack, Quality, QualityOption, SearchResult, SongListDetail,
    SongListPage, SongListSummary, SongListTag,
};
use once_cell::sync::Lazy;
use regex::Regex;

static MINFO_RE: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"level:(\w+),bitrate:(\d+),format:(\w+),size:([\w.]+)").unwrap());

pub fn leaderboard_boards() -> Vec<LeaderboardBoard> {
    let raw = [
        ("93", "飙升榜"),
        ("17", "新歌榜"),
        ("16", "热歌榜"),
        ("158", "抖音热歌榜"),
        ("145", "会员畅听榜"),
        ("187", "流行趋势榜"),
        ("26", "经典怀旧榜"),
        ("104", "华语榜"),
        ("182", "粤语榜"),
        ("22", "欧美榜"),
        ("184", "韩语榜"),
        ("183", "日语榜"),
        ("242", "电音榜"),
        ("278", "古风音乐榜"),
        ("290", "ACG新歌榜"),
    ];
    raw.into_iter()
        .map(|(bid, name)| LeaderboardBoard {
            id: format!("kw__{bid}"),
            name: name.into(),
            bang_id: bid.into(),
            source: MusicSource::Kw,
        })
        .collect()
}

pub fn song_list_tags() -> Vec<SongListTag> {
    vec![
        SongListTag { id: "".into(), name: "全部".into(), category: "默认".into() },
        SongListTag { id: "37".into(), name: "华语".into(), category: "语种".into() },
        SongListTag { id: "13".into(), name: "欧美".into(), category: "语种".into() },
        SongListTag { id: "15".into(), name: "日韩".into(), category: "语种".into() },
        SongListTag { id: "14".into(), name: "粤语".into(), category: "语种".into() },
        SongListTag { id: "1265".into(), name: "流行".into(), category: "风格".into() },
        SongListTag { id: "621".into(), name: "网络".into(), category: "风格".into() },
        SongListTag { id: "180".into(), name: "民谣".into(), category: "风格".into() },
        SongListTag { id: "1876".into(), name: "电子".into(), category: "风格".into() },
        SongListTag { id: "1848".into(), name: "古风".into(), category: "风格".into() },
    ]
}

fn format_singer(raw: &str) -> String {
    raw.replace('&', "、")
}

fn parse_n_minfo(n_minfo: &str) -> Vec<QualityOption> {
    let mut qualities = Vec::new();
    for seg in n_minfo.split(';') {
        if let Some(cap) = MINFO_RE.captures(seg) {
            let bitrate = &cap[2];
            let size = cap[4].to_uppercase();
            let q = match bitrate {
                "4000" => Some(Quality::Flac24Bit),
                "2000" => Some(Quality::Flac),
                "320" => Some(Quality::Mp3_320),
                "128" => Some(Quality::Mp3_128),
                _ => None,
            };
            if let Some(quality) = q {
                if !qualities.iter().any(|x: &QualityOption| x.quality == quality) {
                    qualities.push(QualityOption {
                        quality,
                        size: Some(size),
                        hash: None,
                    });
                }
            }
        }
    }
    qualities.reverse();
    qualities
}

pub async fn search(
    http: &HttpClient,
    keyword: &str,
    page: u32,
    limit: u32,
) -> LxResult<SearchResult> {
    let encoded = urlencoding::encode(keyword);
    let pn = page.saturating_sub(1);
    let url = format!(
        "http://search.kuwo.cn/r.s?client=kt&all={encoded}&pn={pn}&rn={limit}&uid=794762570&ver=kwplayer_ar_9.2.2.1&vipver=1&show_copyright_off=1&newver=1&ft=music&cluster=0&strategy=2012&encoding=utf8&rformat=json&vermerge=1&mobi=1&issubtitle=1"
    );
    let body = http.get_json(&url, None).await?;
    let total: u32 = body
        .get("TOTAL")
        .and_then(|v| v.as_str())
        .and_then(|s| s.parse().ok())
        .unwrap_or(0);
    let mut tracks = Vec::new();
    if let Some(abslist) = body.get("abslist").and_then(|v| v.as_array()) {
        for item in abslist {
            let Some(rid_raw) = item.get("MUSICRID").and_then(|v| v.as_str()) else {
                continue;
            };
            let song_id = rid_raw.replace("MUSIC_", "");
            let name = decode_html_name(item.get("SONGNAME").and_then(|v| v.as_str()).unwrap_or(""));
            let singer = format_singer(&decode_html_name(
                item.get("ARTIST").and_then(|v| v.as_str()).unwrap_or(""),
            ));
            let album_name = decode_html_name(item.get("ALBUM").and_then(|v| v.as_str()).unwrap_or(""));
            let album_id = item.get("ALBUMID").and_then(|v| v.as_str()).map(|s| s.to_string());
            let duration_secs = item
                .get("DURATION")
                .and_then(|v| v.as_str())
                .and_then(|s| s.parse::<u32>().ok());
            let interval = duration_secs.map(format_play_time);
            let qualities = item
                .get("N_MINFO")
                .and_then(|v| v.as_str())
                .map(parse_n_minfo)
                .unwrap_or_default();
            let pic_url = item
                .get("web_albumpic_short")
                .and_then(|v| v.as_str())
                .filter(|s| !s.is_empty())
                .map(|s| {
                    if s.starts_with("http") {
                        s.to_string()
                    } else {
                        format!("https://img1.kuwo.cn/star/albumcover/{s}")
                    }
                });

            tracks.push(MusicTrack {
                id: format!("kw_{song_id}"),
                name,
                singer,
                source: MusicSource::Kw,
                interval,
                duration_secs,
                meta: MusicMeta {
                    song_id,
                    album_id,
                    album_name,
                    pic_url,
                    qualities,
                    ..Default::default()
                },
            });
        }
    }

    let all_page = if limit > 0 { (total + limit - 1) / limit } else { 1 };
    Ok(SearchResult {
        tracks,
        total,
        page,
        limit,
        all_page,
        source: "kw".into(),
    })
}

pub async fn hot_search(http: &HttpClient) -> LxResult<Vec<String>> {
    let url = "http://hotword.kuwo.cn/hotword.s?prod=kwplayer_ar_9.3.0.1&corp=kuwo&newver=2&vipver=9.3.0.1&source=kwplayer_ar_9.3.0.1_40.apk&p2p=1&notrace=0&uid=0&plat=kwplayer_ar&rformat=json&encoding=utf8&tabid=1";
    let body = http.get_json(url, None).await?;
    let mut words = Vec::new();
    if let Some(arr) = body.get("tagvalue").and_then(|v| v.as_array()) {
        for item in arr {
            if let Some(w) = item.get("key").and_then(|v| v.as_str()) {
                words.push(w.to_string());
            }
        }
    }
    Ok(words)
}

pub async fn search_tips(http: &HttpClient, keyword: &str) -> LxResult<Vec<String>> {
    let encoded = urlencoding::encode(keyword);
    let url = format!("https://tips.kuwo.cn/t.s?corp=kuwo&newver=3&p2p=1&notrace=0&c=mbox&w={encoded}&encoding=utf8&rformat=json");
    let body = http.get_json(&url, None).await?;
    let mut tips = Vec::new();
    if let Some(arr) = body.get("WORDITEMS").and_then(|v| v.as_array()) {
        for item in arr {
            if let Some(w) = item.get("RELWORD").and_then(|v| v.as_str()) {
                tips.push(w.to_string());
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
    let pn = page.saturating_sub(1);
    let url = format!(
        "http://kbangserver.kuwo.cn/ksong.s?from=pc&fmt=json&pn={pn}&rn={limit}&type=bang&data=content&id={bang_id}&show_copyright_off=0&pcmp4=1&isbang=1"
    );
    let body = http.get_json(&url, None).await?;
    let total = body
        .get("num")
        .and_then(|v| v.as_str())
        .and_then(|s| s.parse::<u32>().ok())
        .unwrap_or(0);
    let board_name = body
        .get("name")
        .and_then(|v| v.as_str())
        .unwrap_or("酷我榜单")
        .to_string();

    let mut tracks = Vec::new();
    if let Some(list) = body.get("musiclist").and_then(|v| v.as_array()) {
        for item in list {
            let Some(song_id) = item.get("id").and_then(|v| v.as_str()) else {
                continue;
            };
            let name = decode_html_name(item.get("name").and_then(|v| v.as_str()).unwrap_or(""));
            let singer = format_singer(&decode_html_name(
                item.get("artist").and_then(|v| v.as_str()).unwrap_or(""),
            ));
            let album_name = decode_html_name(item.get("album").and_then(|v| v.as_str()).unwrap_or(""));
            let duration_secs = item
                .get("duration")
                .and_then(|v| v.as_str())
                .and_then(|s| s.parse::<u32>().ok());
            let qualities = item
                .get("n_minfo")
                .or_else(|| item.get("N_MINFO"))
                .and_then(|v| v.as_str())
                .map(parse_n_minfo)
                .unwrap_or_else(|| {
                    vec![
                        QualityOption { quality: Quality::Mp3_128, size: None, hash: None },
                        QualityOption { quality: Quality::Mp3_320, size: None, hash: None },
                        QualityOption { quality: Quality::Flac, size: None, hash: None },
                    ]
                });
            tracks.push(MusicTrack {
                id: format!("kw_{song_id}"),
                name,
                singer,
                source: MusicSource::Kw,
                interval: duration_secs.map(format_play_time),
                duration_secs,
                meta: MusicMeta {
                    song_id: song_id.to_string(),
                    album_id: item.get("albumid").and_then(|v| v.as_str()).map(|s| s.to_string()),
                    album_name,
                    pic_url: item.get("pic").and_then(|v| v.as_str()).filter(|s| !s.is_empty()).map(|s| s.to_string()),
                    qualities,
                    ..Default::default()
                },
            });
        }
    }

    Ok(LeaderboardDetail {
        board: LeaderboardBoard {
            id: format!("kw__{bang_id}"),
            name: board_name,
            bang_id: bang_id.into(),
            source: MusicSource::Kw,
        },
        tracks,
        total,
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
    let order = if sort == "new" { "new" } else { "hot" };
    let pn = page.saturating_sub(1);
    let url = if tag_id.is_empty() {
        format!("http://wapi.kuwo.cn/api/pc/classify/playlist/getRcmPlayList?loginUid=0&loginSid=0&appUid=76039576&pn={pn}&rn={limit}&order={order}")
    } else {
        format!("http://wapi.kuwo.cn/api/pc/classify/playlist/getTagPlayList?loginUid=0&loginSid=0&appUid=76039576&pn={pn}&id={tag_id}&rn={limit}")
    };
    let body = http.get_json(&url, None).await?;
    let data = body.get("data").unwrap_or(&serde_json::Value::Null);
    let total = data.get("total").and_then(|v| v.as_u64()).unwrap_or(0) as u32;
    let mut lists = Vec::new();
    if let Some(arr) = data.get("data").and_then(|v| v.as_array()) {
        for item in arr {
            let id = item
                .get("id")
                .and_then(|v| v.as_str().map(|s| s.to_string()).or_else(|| v.as_u64().map(|n| n.to_string())))
                .unwrap_or_default();
            if id.is_empty() {
                continue;
            }
            lists.push(SongListSummary {
                id,
                name: decode_html_name(item.get("name").and_then(|v| v.as_str()).unwrap_or("")),
                author: decode_html_name(item.get("uname").and_then(|v| v.as_str()).unwrap_or("")),
                cover_url: item.get("img").and_then(|v| v.as_str()).map(|s| s.to_string()),
                play_count: item.get("listencnt").and_then(|v| v.as_u64()).map(|n| format!("{:.1}万", n as f64 / 10000.0)),
                total: item.get("total").and_then(|v| v.as_u64()).map(|n| n as u32),
                description: item.get("desc").and_then(|v| v.as_str()).map(decode_html_name),
                source: MusicSource::Kw,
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
    let pn = page.saturating_sub(1);
    let url = format!(
        "http://nplserver.kuwo.cn/pl.svc?op=getlistinfo&pid={list_id}&pn={pn}&rn={limit}&encode=utf8&keyset=pl2012&identity=kuwo&pcmp4=1&vipver=MUSIC_9.0.5.0_W1&newver=1"
    );
    let body = http.get_json(&url, None).await?;
    let total = body.get("total").and_then(|v| v.as_u64()).unwrap_or(0) as u32;
    let info = SongListSummary {
        id: list_id.into(),
        name: decode_html_name(body.get("title").and_then(|v| v.as_str()).unwrap_or("酷我歌单")),
        author: decode_html_name(body.get("uname").and_then(|v| v.as_str()).unwrap_or("")),
        cover_url: body.get("pic").and_then(|v| v.as_str()).map(|s| s.to_string()),
        play_count: body.get("playnum").and_then(|v| v.as_u64()).map(|n| format!("{n}")),
        total: Some(total),
        description: body.get("info").and_then(|v| v.as_str()).map(decode_html_name),
        source: MusicSource::Kw,
    };

    let mut tracks = Vec::new();
    if let Some(arr) = body.get("musiclist").and_then(|v| v.as_array()) {
        for item in arr {
            let Some(song_id) = item.get("id").and_then(|v| v.as_str()) else {
                continue;
            };
            let duration_secs = item
                .get("duration")
                .and_then(|v| v.as_str())
                .and_then(|s| s.parse::<u32>().ok());
            let qualities = item
                .get("N_MINFO")
                .and_then(|v| v.as_str())
                .map(parse_n_minfo)
                .unwrap_or_default();
            tracks.push(MusicTrack {
                id: format!("kw_{song_id}"),
                name: decode_html_name(item.get("name").and_then(|v| v.as_str()).unwrap_or("")),
                singer: format_singer(&decode_html_name(
                    item.get("artist").and_then(|v| v.as_str()).unwrap_or(""),
                )),
                source: MusicSource::Kw,
                interval: duration_secs.map(format_play_time),
                duration_secs,
                meta: MusicMeta {
                    song_id: song_id.to_string(),
                    album_id: item.get("albumid").and_then(|v| v.as_str()).map(|s| s.to_string()),
                    album_name: decode_html_name(item.get("album").and_then(|v| v.as_str()).unwrap_or("")),
                    pic_url: None,
                    qualities,
                    ..Default::default()
                },
            });
        }
    }

    Ok(SongListDetail { info, tracks, total, page, limit })
}

pub async fn get_lyric(http: &HttpClient, song_id: &str) -> LxResult<LyricBundle> {
    let url = format!("http://m.kuwo.cn/newh5/singles/songinfoandlrc?musicId={song_id}");
    let body = http.get_json(&url, None).await?;
    let mut lrc_lines = Vec::new();
    if let Some(arr) = body
        .get("data")
        .and_then(|d| d.get("lrclist"))
        .and_then(|l| l.as_array())
    {
        for item in arr {
            let time_f: f64 = item
                .get("time")
                .and_then(|v| v.as_str())
                .and_then(|s| s.parse().ok())
                .unwrap_or(0.0);
            let text = item.get("lineLyric").and_then(|v| v.as_str()).unwrap_or("");
            let mins = (time_f / 60.0).floor() as u32;
            let secs = time_f % 60.0;
            lrc_lines.push(format!("[{:02}:{:05.2}]{}", mins, secs, text));
        }
    }
    if lrc_lines.is_empty() {
        return Err(LxError::NotFound("Kuwo lyric not found".into()));
    }
    let raw = lrc_lines.join("\n");
    Ok(parse_lyric_bundle(&raw, None, None, None))
}

pub async fn get_pic(http: &HttpClient, song_id: &str) -> LxResult<String> {
    let url = format!("http://artistpicserver.kuwo.cn/pic.web?corp=kuwo&type=rid_pic&pictype=500&size=500&rid={song_id}");
    let text = http.get_text(&url, None).await?;
    let trimmed = text.trim();
    if trimmed.starts_with("http") {
        Ok(trimmed.to_string())
    } else {
        Err(LxError::NotFound("Kuwo pic not found".into()))
    }
}
