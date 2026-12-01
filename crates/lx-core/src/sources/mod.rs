pub mod kg;
pub mod kw;
pub mod mg;
pub mod tx;
pub mod wy;

use crate::error::{LxError, LxResult};
use crate::http::HttpClient;
use crate::models::{
    LeaderboardBoard, LeaderboardDetail, LyricBundle, MusicSource, MusicTrack, SearchResult,
    SongListDetail, SongListPage, SongListTag,
};
use futures::future::join_all;

pub async fn search_single(
    http: &HttpClient,
    source: MusicSource,
    keyword: &str,
    page: u32,
    limit: u32,
) -> LxResult<SearchResult> {
    match source {
        MusicSource::Kw => kw::search(http, keyword, page, limit).await,
        MusicSource::Kg => kg::search(http, keyword, page, limit).await,
        MusicSource::Tx => tx::search(http, keyword, page, limit).await,
        MusicSource::Wy => wy::search(http, keyword, page, limit).await,
        MusicSource::Mg => mg::search(http, keyword, page, limit).await,
        MusicSource::Local => Err(LxError::InvalidInput("Cannot online search local source".into())),
    }
}

/// Aggregated search across all 5 online sources concurrently, interleaved by rank.
pub async fn search_all(
    http: &HttpClient,
    keyword: &str,
    page: u32,
    limit: u32,
) -> LxResult<SearchResult> {
    let per_source = (limit / 3).max(10);
    let futs = MusicSource::all_online().iter().map(|&src| async move {
        search_single(http, src, keyword, page, per_source).await.ok()
    });
    let results: Vec<SearchResult> = join_all(futs).await.into_iter().flatten().collect();

    let mut total = 0u32;
    let mut iterators: Vec<std::vec::IntoIter<MusicTrack>> = results
        .into_iter()
        .map(|r| {
            total = total.saturating_add(r.total);
            r.tracks.into_iter()
        })
        .collect();

    let mut merged = Vec::new();
    loop {
        let mut progressed = false;
        for it in &mut iterators {
            if let Some(track) = it.next() {
                merged.push(track);
                progressed = true;
            }
        }
        if !progressed {
            break;
        }
    }

    Ok(SearchResult {
        tracks: merged,
        total,
        page,
        limit,
        all_page: 20,
        source: "all".into(),
    })
}

pub async fn hot_search(http: &HttpClient, source: MusicSource) -> LxResult<Vec<String>> {
    match source {
        MusicSource::Kw => kw::hot_search(http).await,
        MusicSource::Kg => kg::hot_search(http).await,
        MusicSource::Tx => tx::hot_search(http).await,
        MusicSource::Wy => wy::hot_search(http).await,
        MusicSource::Mg | MusicSource::Local => kw::hot_search(http).await,
    }
}

pub async fn search_tips(
    http: &HttpClient,
    source: MusicSource,
    keyword: &str,
) -> LxResult<Vec<String>> {
    match source {
        MusicSource::Kw => kw::search_tips(http, keyword).await,
        MusicSource::Kg => kg::search_tips(http, keyword).await,
        MusicSource::Tx => tx::search_tips(http, keyword).await,
        _ => kw::search_tips(http, keyword).await,
    }
}

pub fn leaderboard_boards(source: MusicSource) -> Vec<LeaderboardBoard> {
    match source {
        MusicSource::Kw => kw::leaderboard_boards(),
        MusicSource::Kg => kg::leaderboard_boards(),
        MusicSource::Tx => tx::leaderboard_boards(),
        MusicSource::Wy => wy::leaderboard_boards(),
        MusicSource::Mg => mg::leaderboard_boards(),
        MusicSource::Local => Vec::new(),
    }
}

pub async fn leaderboard_detail(
    http: &HttpClient,
    source: MusicSource,
    bang_id: &str,
    page: u32,
    limit: u32,
) -> LxResult<LeaderboardDetail> {
    match source {
        MusicSource::Kw => kw::leaderboard_detail(http, bang_id, page, limit).await,
        MusicSource::Kg => kg::leaderboard_detail(http, bang_id, page, limit).await,
        MusicSource::Tx => tx::leaderboard_detail(http, bang_id, page, limit).await,
        MusicSource::Wy => wy::leaderboard_detail(http, bang_id, page, limit).await,
        MusicSource::Mg => mg::leaderboard_detail(http, bang_id, page, limit).await,
        MusicSource::Local => Err(LxError::InvalidInput("Local has no leaderboard".into())),
    }
}

pub fn song_list_tags(source: MusicSource) -> Vec<SongListTag> {
    match source {
        MusicSource::Kw => kw::song_list_tags(),
        MusicSource::Kg => kg::song_list_tags(),
        MusicSource::Tx => tx::song_list_tags(),
        MusicSource::Wy => wy::song_list_tags(),
        MusicSource::Mg => mg::song_list_tags(),
        MusicSource::Local => Vec::new(),
    }
}

pub async fn song_list_page(
    http: &HttpClient,
    source: MusicSource,
    tag_id: &str,
    sort: &str,
    page: u32,
    limit: u32,
) -> LxResult<SongListPage> {
    match source {
        MusicSource::Kw => kw::song_list_page(http, tag_id, sort, page, limit).await,
        MusicSource::Kg => kg::song_list_page(http, tag_id, sort, page, limit).await,
        MusicSource::Tx => tx::song_list_page(http, tag_id, sort, page, limit).await,
        MusicSource::Wy => wy::song_list_page(http, tag_id, sort, page, limit).await,
        MusicSource::Mg => mg::song_list_page(http, tag_id, sort, page, limit).await,
        MusicSource::Local => Err(LxError::InvalidInput("Local has no song lists".into())),
    }
}

pub async fn song_list_detail(
    http: &HttpClient,
    source: MusicSource,
    list_id: &str,
    page: u32,
    limit: u32,
) -> LxResult<SongListDetail> {
    match source {
        MusicSource::Kw => kw::song_list_detail(http, list_id, page, limit).await,
        MusicSource::Kg => kg::song_list_detail(http, list_id, page, limit).await,
        MusicSource::Tx => tx::song_list_detail(http, list_id, page, limit).await,
        MusicSource::Wy => wy::song_list_detail(http, list_id, page, limit).await,
        MusicSource::Mg => mg::song_list_detail(http, list_id, page, limit).await,
        MusicSource::Local => Err(LxError::InvalidInput("Local has no online song list".into())),
    }
}

pub async fn get_lyric(http: &HttpClient, track: &MusicTrack) -> LxResult<LyricBundle> {
    match track.source {
        MusicSource::Kw => kw::get_lyric(http, &track.meta.song_id).await,
        MusicSource::Kg => {
            let hash = track.meta.hash.as_deref().unwrap_or("");
            let dur_ms = track.duration_secs.unwrap_or(0) as u64 * 1000;
            kg::get_lyric(http, hash, &track.name, dur_ms).await
        }
        MusicSource::Tx => tx::get_lyric(http, &track.meta.song_id).await,
        MusicSource::Wy => wy::get_lyric(http, &track.meta.song_id).await,
        MusicSource::Mg => mg::get_lyric(http, track.meta.lrc_url.as_deref()).await,
        MusicSource::Local => Err(LxError::NotFound("Local lyric not found".into())),
    }
}

pub async fn get_pic(http: &HttpClient, track: &MusicTrack) -> LxResult<String> {
    if let Some(ref url) = track.meta.pic_url {
        if url.starts_with("http") {
            return Ok(url.clone());
        }
    }
    match track.source {
        MusicSource::Kw => kw::get_pic(http, &track.meta.song_id).await,
        _ => Err(LxError::NotFound("Cover image not available".into())),
    }
}

/// Cross-source smart track matching (ported & refined from LX Music's `findMusic`).
pub async fn find_other_sources(http: &HttpClient, track: &MusicTrack) -> Vec<MusicTrack> {
    let query = format!("{} {}", track.name.trim(), track.singer.trim()).trim().to_string();
    let futs = MusicSource::all_online()
        .iter()
        .filter(|&&s| s != track.source)
        .map(|&src| {
            let q = query.clone();
            async move { search_single(http, src, &q, 1, 15).await.ok() }
        });

    let results: Vec<SearchResult> = join_all(futs).await.into_iter().flatten().collect();

    let norm = |s: &str| -> String {
        s.to_lowercase()
            .chars()
            .filter(|c| c.is_alphanumeric())
            .collect()
    };

    let target_name = norm(&track.name);
    let target_singer = norm(&track.singer);
    let target_album = norm(&track.meta.album_name);
    let target_dur = track.duration_secs.unwrap_or(0);

    let mut scored: Vec<(i32, MusicTrack)> = Vec::new();
    for res in results {
        let mut best_for_source: Option<(i32, MusicTrack)> = None;
        for cand in res.tracks {
            let c_name = norm(&cand.name);
            let c_singer = norm(&cand.singer);
            let c_album = norm(&cand.meta.album_name);
            let c_dur = cand.duration_secs.unwrap_or(0);

            if target_dur > 0 && c_dur > 0 && target_dur.abs_diff(c_dur) > 6 {
                continue;
            }

            let mut score = 0;
            if c_name == target_name {
                score += 50;
            } else if c_name.contains(&target_name) || target_name.contains(&c_name) {
                score += 25;
            } else {
                continue;
            }

            if !target_singer.is_empty() {
                if c_singer == target_singer {
                    score += 35;
                } else if c_singer.contains(&target_singer) || target_singer.contains(&c_singer) {
                    score += 20;
                }
            }

            if !target_album.is_empty() && c_album == target_album {
                score += 15;
            }
            if target_dur > 0 && c_dur > 0 && target_dur.abs_diff(c_dur) <= 2 {
                score += 10;
            }

            if best_for_source.as_ref().map(|(s, _)| score > *s).unwrap_or(true) {
                best_for_source = Some((score, cand));
            }
        }
        if let Some(best) = best_for_source {
            scored.push(best);
        }
    }

    scored.sort_by(|a, b| b.0.cmp(&a.0));
    scored.into_iter().map(|(_, t)| t).collect()
}
