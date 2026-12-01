use crate::models::{LyricBundle, LyricLine, LyricWord};
use once_cell::sync::Lazy;
use regex::Regex;
use std::collections::BTreeMap;

static LINE_TIME_RE: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]").unwrap());

/// Matches LX word-by-word format: `<start_ms,duration_ms>word`
static LX_WORD_RE: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"<(\d+),(\d+)>([^<]*)").unwrap());

/// Matches NetEase YRC line format: `[start_ms,duration_ms](word_start,word_dur,0)text...`
static YRC_LINE_RE: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"^\[(\d+),(\d+)\](.+)$").unwrap());
static YRC_WORD_RE: Lazy<Regex> =
    Lazy::new(|| Regex::new(r"\((\d+),(\d+),\d+\)([^(]*)").unwrap());

fn parse_ms(min: &str, sec: &str, frac: Option<&str>) -> u64 {
    let m: u64 = min.parse().unwrap_or(0);
    let s: u64 = sec.parse().unwrap_or(0);
    let ms: u64 = match frac {
        Some(f) if f.len() == 1 => f.parse::<u64>().unwrap_or(0) * 100,
        Some(f) if f.len() == 2 => f.parse::<u64>().unwrap_or(0) * 10,
        Some(f) => f[..3.min(f.len())].parse::<u64>().unwrap_or(0),
        None => 0,
    };
    m * 60_000 + s * 1_000 + ms
}

/// Parse standard LRC text into `(time_ms, text)` map.
fn parse_lrc_map(raw: &str) -> BTreeMap<u64, String> {
    let mut map = BTreeMap::new();
    for line in raw.lines() {
        let line = line.trim();
        if line.is_empty() {
            continue;
        }
        let mut times = Vec::new();
        let mut last_end = 0;
        for cap in LINE_TIME_RE.captures_iter(line) {
            if let (Some(m), Some(s)) = (cap.get(1), cap.get(2)) {
                let frac = cap.get(3).map(|f| f.as_str());
                times.push(parse_ms(m.as_str(), s.as_str(), frac));
                last_end = cap.get(0).unwrap().end();
            }
        }
        if times.is_empty() {
            continue;
        }
        let text = line[last_end..].trim().to_string();
        if text.is_empty() {
            continue;
        }
        for t in times {
            map.insert(t, text.clone());
        }
    }
    map
}

/// Parse LX word-by-word (`<start,dur>word`) or NetEase YRC (`[lineStart,lineDur](wStart,wDur,0)word`) lyrics.
fn parse_word_lyrics(raw: &str) -> Vec<(u64, String, Vec<LyricWord>)> {
    let mut result = Vec::new();
    for line in raw.lines() {
        let line = line.trim();
        if line.is_empty() {
            continue;
        }

        // Try YRC format first
        if let Some(cap) = YRC_LINE_RE.captures(line) {
            let line_start: u64 = cap[1].parse().unwrap_or(0);
            let body = &cap[3];
            let mut words = Vec::new();
            let mut full_text = String::new();
            for wcap in YRC_WORD_RE.captures_iter(body) {
                let ws: u64 = wcap[1].parse().unwrap_or(0);
                let wd: u64 = wcap[2].parse().unwrap_or(0);
                let wt = wcap[3].to_string();
                full_text.push_str(&wt);
                words.push(LyricWord {
                    start_ms: ws,
                    duration_ms: wd,
                    text: wt,
                });
            }
            if !words.is_empty() {
                result.push((line_start, full_text.trim().to_string(), words));
                continue;
            }
        }

        // Try LX `<start,dur>word` format
        if let Some(cap) = LINE_TIME_RE.captures(line) {
            let line_start = parse_ms(&cap[1], &cap[2], cap.get(3).map(|m| m.as_str()));
            let body = &line[cap.get(0).unwrap().end()..];
            let mut words = Vec::new();
            let mut full_text = String::new();
            for wcap in LX_WORD_RE.captures_iter(body) {
                let offset: u64 = wcap[1].parse().unwrap_or(0);
                let dur: u64 = wcap[2].parse().unwrap_or(0);
                let wt = wcap[3].to_string();
                full_text.push_str(&wt);
                words.push(LyricWord {
                    start_ms: line_start + offset,
                    duration_ms: dur,
                    text: wt,
                });
            }
            if !words.is_empty() {
                result.push((line_start, full_text.trim().to_string(), words));
            }
        }
    }
    result.sort_by_key(|(t, _, _)| *t);
    result
}

/// Find closest timestamp within +/- 500ms tolerance.
fn find_nearest(map: &BTreeMap<u64, String>, target_ms: u64) -> Option<String> {
    if let Some(exact) = map.get(&target_ms) {
        return Some(exact.clone());
    }
    let min_t = target_ms.saturating_sub(500);
    let max_t = target_ms.saturating_add(500);
    map.range(min_t..=max_t)
        .min_by_key(|(t, _)| t.abs_diff(target_ms))
        .map(|(_, v)| v.clone())
}

pub fn parse_lyric_bundle(
    raw_lyric: &str,
    raw_tlyric: Option<&str>,
    raw_rlyric: Option<&str>,
    raw_lxlyric: Option<&str>,
) -> LyricBundle {
    let t_map = raw_tlyric.map(parse_lrc_map).unwrap_or_default();
    let r_map = raw_rlyric.map(parse_lrc_map).unwrap_or_default();

    let word_lines = raw_lxlyric
        .map(parse_word_lyrics)
        .filter(|v| !v.is_empty());

    let lines = if let Some(wlines) = word_lines {
        wlines
            .into_iter()
            .map(|(time_ms, text, words)| LyricLine {
                time_ms,
                text,
                translation: find_nearest(&t_map, time_ms),
                romaji: find_nearest(&r_map, time_ms),
                words,
            })
            .collect()
    } else {
        let base_map = parse_lrc_map(raw_lyric);
        base_map
            .into_iter()
            .map(|(time_ms, text)| LyricLine {
                time_ms,
                text,
                translation: find_nearest(&t_map, time_ms),
                romaji: find_nearest(&r_map, time_ms),
                words: Vec::new(),
            })
            .collect()
    };

    LyricBundle {
        raw_lyric: raw_lyric.to_string(),
        raw_tlyric: raw_tlyric.map(|s| s.to_string()),
        raw_rlyric: raw_rlyric.map(|s| s.to_string()),
        raw_lxlyric: raw_lxlyric.map(|s| s.to_string()),
        lines,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_parse_lrc_with_translation() {
        let lrc = "[00:01.20]Hello world\n[00:05.50]Second line";
        let tlrc = "[00:01.25]你好世界\n[00:05.50]第二行";
        let bundle = parse_lyric_bundle(lrc, Some(tlrc), None, None);
        assert_eq!(bundle.lines.len(), 2);
        assert_eq!(bundle.lines[0].time_ms, 1200);
        assert_eq!(bundle.lines[0].translation.as_deref(), Some("你好世界"));
    }

    #[test]
    fn test_parse_yrc_words() {
        let yrc = "[1000,2000](1000,500,0)你(1500,500,0)好";
        let bundle = parse_lyric_bundle("", None, None, Some(yrc));
        assert_eq!(bundle.lines.len(), 1);
        assert_eq!(bundle.lines[0].words.len(), 2);
        assert_eq!(bundle.lines[0].text, "你好");
    }
}
