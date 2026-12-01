use serde::{Deserialize, Serialize};
use std::collections::HashMap;

/// Active music sources (legacy defunct sources xm/bd removed).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum MusicSource {
    Kw,
    Kg,
    Tx,
    Wy,
    Mg,
    Local,
}

impl MusicSource {
    pub fn as_str(&self) -> &'static str {
        match self {
            MusicSource::Kw => "kw",
            MusicSource::Kg => "kg",
            MusicSource::Tx => "tx",
            MusicSource::Wy => "wy",
            MusicSource::Mg => "mg",
            MusicSource::Local => "local",
        }
    }

    pub fn display_name(&self) -> &'static str {
        match self {
            MusicSource::Kw => "酷我音乐",
            MusicSource::Kg => "酷狗音乐",
            MusicSource::Tx => "QQ音乐",
            MusicSource::Wy => "网易云音乐",
            MusicSource::Mg => "咪咕音乐",
            MusicSource::Local => "本地音乐",
        }
    }

    pub fn from_str_opt(s: &str) -> Option<Self> {
        match s.to_lowercase().as_str() {
            "kw" => Some(MusicSource::Kw),
            "kg" => Some(MusicSource::Kg),
            "tx" => Some(MusicSource::Tx),
            "wy" => Some(MusicSource::Wy),
            "mg" => Some(MusicSource::Mg),
            "local" => Some(MusicSource::Local),
            _ => None,
        }
    }

    pub fn all_online() -> &'static [MusicSource] {
        &[
            MusicSource::Kw,
            MusicSource::Kg,
            MusicSource::Tx,
            MusicSource::Wy,
            MusicSource::Mg,
        ]
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub enum Quality {
    #[serde(rename = "128k")]
    Mp3_128,
    #[serde(rename = "320k")]
    Mp3_320,
    #[serde(rename = "flac")]
    Flac,
    #[serde(rename = "flac24bit")]
    Flac24Bit,
}

impl Quality {
    pub fn as_str(&self) -> &'static str {
        match self {
            Quality::Mp3_128 => "128k",
            Quality::Mp3_320 => "320k",
            Quality::Flac => "flac",
            Quality::Flac24Bit => "flac24bit",
        }
    }

    pub fn from_str_opt(s: &str) -> Option<Self> {
        match s {
            "128k" => Some(Quality::Mp3_128),
            "320k" => Some(Quality::Mp3_320),
            "flac" => Some(Quality::Flac),
            "flac24bit" => Some(Quality::Flac24Bit),
            _ => None,
        }
    }

    pub fn ext(&self) -> &'static str {
        match self {
            Quality::Mp3_128 | Quality::Mp3_320 => "mp3",
            Quality::Flac | Quality::Flac24Bit => "flac",
        }
    }

    /// Fallback priority order starting from preferred quality downward.
    pub fn fallback_chain(&self) -> Vec<Quality> {
        match self {
            Quality::Flac24Bit => vec![Quality::Flac24Bit, Quality::Flac, Quality::Mp3_320, Quality::Mp3_128],
            Quality::Flac => vec![Quality::Flac, Quality::Mp3_320, Quality::Mp3_128, Quality::Flac24Bit],
            Quality::Mp3_320 => vec![Quality::Mp3_320, Quality::Mp3_128, Quality::Flac, Quality::Flac24Bit],
            Quality::Mp3_128 => vec![Quality::Mp3_128, Quality::Mp3_320, Quality::Flac, Quality::Flac24Bit],
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct QualityOption {
    pub quality: Quality,
    pub size: Option<String>,
    /// Kugou per-quality file hash
    #[serde(skip_serializing_if = "Option::is_none")]
    pub hash: Option<String>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct MusicMeta {
    pub song_id: String,
    pub album_id: Option<String>,
    pub album_name: String,
    pub pic_url: Option<String>,
    pub qualities: Vec<QualityOption>,
    // Platform-specific identifiers required by LX custom source scripts
    #[serde(skip_serializing_if = "Option::is_none")]
    pub hash: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub album_audio_id: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub str_media_mid: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub album_mid: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub copyright_id: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub lrc_url: Option<String>,
    // Local file fields
    #[serde(skip_serializing_if = "Option::is_none")]
    pub file_path: Option<String>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub ext: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct MusicTrack {
    /// Globally unique ID, e.g. "kw_12345" or "local_<hash>"
    pub id: String,
    pub name: String,
    pub singer: String,
    pub source: MusicSource,
    /// Formatted duration string like "03:45"
    pub interval: Option<String>,
    /// Duration in seconds
    pub duration_secs: Option<u32>,
    pub meta: MusicMeta,
}

impl MusicTrack {
    /// Convert to the exact JSON structure expected by LX Music v2 custom source scripts (`musicInfo`).
    pub fn to_lx_script_music_info(&self) -> serde_json::Value {
        let mut types = Vec::new();
        let mut _types = serde_json::Map::new();
        for q in &self.meta.qualities {
            let mut item = serde_json::Map::new();
            item.insert("type".into(), serde_json::Value::String(q.quality.as_str().into()));
            item.insert(
                "size".into(),
                q.size.clone().map(serde_json::Value::String).unwrap_or(serde_json::Value::Null),
            );
            let mut map_item = serde_json::Map::new();
            map_item.insert(
                "size".into(),
                q.size.clone().map(serde_json::Value::String).unwrap_or(serde_json::Value::Null),
            );
            if let Some(ref h) = q.hash {
                item.insert("hash".into(), serde_json::Value::String(h.clone()));
                map_item.insert("hash".into(), serde_json::Value::String(h.clone()));
            }
            types.push(serde_json::Value::Object(item));
            _types.insert(q.quality.as_str().into(), serde_json::Value::Object(map_item));
        }

        let mut obj = serde_json::Map::new();
        obj.insert("id".into(), serde_json::Value::String(self.id.clone()));
        obj.insert("name".into(), serde_json::Value::String(self.name.clone()));
        obj.insert("singer".into(), serde_json::Value::String(self.singer.clone()));
        obj.insert("source".into(), serde_json::Value::String(self.source.as_str().into()));
        obj.insert(
            "interval".into(),
            self.interval.clone().map(serde_json::Value::String).unwrap_or(serde_json::Value::Null),
        );
        obj.insert("songmid".into(), serde_json::Value::String(self.meta.song_id.clone()));
        obj.insert("albumName".into(), serde_json::Value::String(self.meta.album_name.clone()));
        obj.insert(
            "albumId".into(),
            serde_json::Value::String(self.meta.album_id.clone().unwrap_or_default()),
        );
        obj.insert(
            "img".into(),
            self.meta.pic_url.clone().map(serde_json::Value::String).unwrap_or(serde_json::Value::Null),
        );
        if let Some(ref h) = self.meta.hash {
            obj.insert("hash".into(), serde_json::Value::String(h.clone()));
        }
        if let Some(ref aid) = self.meta.album_audio_id {
            obj.insert("albumAudioId".into(), serde_json::Value::String(aid.clone()));
        }
        if let Some(ref mid) = self.meta.str_media_mid {
            obj.insert("strMediaMid".into(), serde_json::Value::String(mid.clone()));
        }
        if let Some(ref amid) = self.meta.album_mid {
            obj.insert("albumMid".into(), serde_json::Value::String(amid.clone()));
        }
        if let Some(ref cid) = self.meta.copyright_id {
            obj.insert("copyrightId".into(), serde_json::Value::String(cid.clone()));
        }
        obj.insert("types".into(), serde_json::Value::Array(types.clone()));
        obj.insert("_types".into(), serde_json::Value::Object(_types.clone()));

        // Also provide nested `meta` object for scripts using LX v2 schema
        let mut meta = serde_json::Map::new();
        meta.insert("songId".into(), serde_json::Value::String(self.meta.song_id.clone()));
        meta.insert("albumName".into(), serde_json::Value::String(self.meta.album_name.clone()));
        meta.insert(
            "picUrl".into(),
            self.meta.pic_url.clone().map(serde_json::Value::String).unwrap_or(serde_json::Value::Null),
        );
        meta.insert("qualitys".into(), serde_json::Value::Array(types));
        meta.insert("_qualitys".into(), serde_json::Value::Object(_types));
        if let Some(ref h) = self.meta.hash {
            meta.insert("hash".into(), serde_json::Value::String(h.clone()));
        }
        if let Some(ref mid) = self.meta.str_media_mid {
            meta.insert("strMediaMid".into(), serde_json::Value::String(mid.clone()));
        }
        if let Some(ref cid) = self.meta.copyright_id {
            meta.insert("copyrightId".into(), serde_json::Value::String(cid.clone()));
        }
        obj.insert("meta".into(), serde_json::Value::Object(meta));

        serde_json::Value::Object(obj)
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SearchResult {
    pub tracks: Vec<MusicTrack>,
    pub total: u32,
    pub page: u32,
    pub limit: u32,
    pub all_page: u32,
    pub source: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LeaderboardBoard {
    pub id: String,
    pub name: String,
    pub bang_id: String,
    pub source: MusicSource,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LeaderboardDetail {
    pub board: LeaderboardBoard,
    pub tracks: Vec<MusicTrack>,
    pub total: u32,
    pub page: u32,
    pub limit: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SongListTag {
    pub id: String,
    pub name: String,
    pub category: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SongListSummary {
    pub id: String,
    pub name: String,
    pub author: String,
    pub cover_url: Option<String>,
    pub play_count: Option<String>,
    pub total: Option<u32>,
    pub description: Option<String>,
    pub source: MusicSource,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SongListPage {
    pub lists: Vec<SongListSummary>,
    pub total: u32,
    pub page: u32,
    pub limit: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SongListDetail {
    pub info: SongListSummary,
    pub tracks: Vec<MusicTrack>,
    pub total: u32,
    pub page: u32,
    pub limit: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LyricWord {
    pub start_ms: u64,
    pub duration_ms: u64,
    pub text: String,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LyricLine {
    pub time_ms: u64,
    pub text: String,
    pub translation: Option<String>,
    pub romaji: Option<String>,
    pub words: Vec<LyricWord>,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize)]
pub struct LyricBundle {
    pub raw_lyric: String,
    pub raw_tlyric: Option<String>,
    pub raw_rlyric: Option<String>,
    pub raw_lxlyric: Option<String>,
    pub lines: Vec<LyricLine>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Playlist {
    pub id: String,
    pub name: String,
    pub is_system: bool,
    pub source: Option<MusicSource>,
    pub source_list_id: Option<String>,
    pub position: i64,
    pub track_count: u32,
    pub updated_at: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct UserApiSourceCap {
    pub source: String,
    pub actions: Vec<String>,
    pub qualities: Vec<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct UserApiInfo {
    pub id: String,
    pub name: String,
    pub description: String,
    pub author: String,
    pub homepage: String,
    pub version: String,
    pub enabled: bool,
    pub status_message: Option<String>,
    pub capabilities: Vec<UserApiSourceCap>,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub enum DownloadStatus {
    Pending,
    Downloading,
    Paused,
    Completed,
    Failed,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DownloadTask {
    pub id: String,
    pub track: MusicTrack,
    pub quality: Quality,
    pub status: DownloadStatus,
    pub status_text: String,
    pub downloaded_bytes: u64,
    pub total_bytes: u64,
    pub file_path: String,
    pub created_at: i64,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DislikeRule {
    pub id: i64,
    pub name: Option<String>,
    pub singer: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ResolvedAudioUrl {
    pub url: String,
    pub quality: Quality,
    pub source: MusicSource,
    /// If auto-switched to another source, carries the matched track
    pub matched_track: Option<MusicTrack>,
    pub from_cache: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct AppSettings {
    pub preferred_quality: Quality,
    pub auto_switch_source: bool,
    pub download_dir: String,
    pub file_name_template: String,
    pub write_metadata_tags: bool,
    pub embed_lyric_in_file: bool,
    pub max_concurrent_downloads: u32,
    pub proxy_url: Option<String>,
    pub active_user_api_id: Option<String>,
    pub sync_server_url: Option<String>,
    pub sync_auth_code: Option<String>,
    pub theme_id: String,
    pub desktop_lyric_enabled: bool,
    pub desktop_lyric_locked: bool,
    pub desktop_lyric_font_size: f32,
    pub show_translation: bool,
    pub show_romaji: bool,
    pub extra: HashMap<String, String>,
}

impl Default for AppSettings {
    fn default() -> Self {
        Self {
            preferred_quality: Quality::Flac,
            auto_switch_source: true,
            download_dir: String::new(),
            file_name_template: "{singer} - {name}".into(),
            write_metadata_tags: true,
            embed_lyric_in_file: true,
            max_concurrent_downloads: 3,
            proxy_url: None,
            active_user_api_id: None,
            sync_server_url: None,
            sync_auth_code: None,
            theme_id: "emerald".into(),
            desktop_lyric_enabled: false,
            desktop_lyric_locked: false,
            desktop_lyric_font_size: 24.0,
            show_translation: true,
            show_romaji: false,
            extra: HashMap::new(),
        }
    }
}

pub fn format_play_time(secs: u32) -> String {
    let m = secs / 60;
    let s = secs % 60;
    format!("{:02}:{:02}", m, s)
}

pub fn format_size(bytes: u64) -> String {
    if bytes == 0 {
        return "0B".into();
    }
    const UNITS: [&str; 4] = ["B", "KB", "MB", "GB"];
    let mut size = bytes as f64;
    let mut idx = 0;
    while size >= 1024.0 && idx < UNITS.len() - 1 {
        size /= 1024.0;
        idx += 1;
    }
    if idx == 0 {
        format!("{}B", bytes)
    } else {
        format!("{:.2}{}", size, UNITS[idx])
    }
}

pub fn decode_html_name(input: &str) -> String {
    html_escape::decode_html_entities(input).trim().to_string()
}
