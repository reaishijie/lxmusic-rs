use crate::crypto::zlib_inflate;
use crate::db::{DEFAULT_PLAYLIST_ID, LOVE_PLAYLIST_ID};
use crate::engine::LxMusicEngine;
use crate::error::{LxError, LxResult};
use crate::models::{MusicMeta, MusicSource, MusicTrack, Quality, QualityOption};
use base64::Engine;
use rusqlite::{Connection, OpenFlags};
use serde::{Deserialize, Serialize};
use std::collections::HashMap;
use std::path::{Path, PathBuf};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct LegacyImportReport {
    pub playlists_imported: u32,
    pub tracks_imported: u32,
    pub user_apis_imported: u32,
    pub dislikes_imported: u32,
    pub settings_imported: bool,
    pub active_api_name: Option<String>,
}

/// Detect the default legacy `lx-music-desktop/LxDatas` directory on macOS.
pub fn detect_default_legacy_dir() -> Option<PathBuf> {
    let home = std::env::var("HOME").ok()?;
    let candidate = PathBuf::from(home)
        .join("Library")
        .join("Application Support")
        .join("lx-music-desktop")
        .join("LxDatas");
    if candidate.is_dir() {
        Some(candidate)
    } else {
        None
    }
}

/// Read-only migration from legacy `lx-music-desktop/LxDatas` into `LxMusicEngine`.
pub async fn import_legacy_lx_desktop(
    engine: &LxMusicEngine,
    legacy_dir_opt: Option<&Path>,
) -> LxResult<LegacyImportReport> {
    let legacy_dir = match legacy_dir_opt {
        Some(p) => p.to_path_buf(),
        None => detect_default_legacy_dir().ok_or_else(|| {
            LxError::NotFound("未检测到原版 LX Music 数据目录 (~/Library/Application Support/lx-music-desktop/LxDatas)".into())
        })?,
    };

    if !legacy_dir.is_dir() {
        return Err(LxError::NotFound(format!(
            "目录不存在: {}",
            legacy_dir.display()
        )));
    }

    let mut report = LegacyImportReport {
        playlists_imported: 0,
        tracks_imported: 0,
        user_apis_imported: 0,
        dislikes_imported: 0,
        settings_imported: false,
        active_api_name: None,
    };

    // 1. Import settings from config_v2.json
    let mut legacy_active_api_id: Option<String> = None;
    let config_path = legacy_dir.join("config_v2.json");
    if config_path.is_file() {
        if let Ok(raw) = std::fs::read_to_string(&config_path) {
            if let Ok(val) = serde_json::from_str::<serde_json::Value>(&raw) {
                if let Some(setting) = val.get("setting").and_then(|v| v.as_object()) {
                    let mut current = engine.get_settings()?;

                    if let Some(api_src) = setting.get("common.apiSource").and_then(|v| v.as_str()) {
                        if api_src.starts_with("user_api_") {
                            legacy_active_api_id = Some(api_src.to_string());
                        }
                    }
                    if let Some(q_str) = setting.get("player.playQuality").and_then(|v| v.as_str()) {
                        if let Some(q) = Quality::from_str_opt(q_str) {
                            current.preferred_quality = q;
                        }
                    }
                    if let Some(v) = setting.get("player.isShowLyricTranslation").and_then(|v| v.as_bool()) {
                        current.show_translation = v;
                    }
                    if let Some(v) = setting.get("player.isShowLyricRoma").and_then(|v| v.as_bool()) {
                        current.show_romaji = v;
                    }
                    if let Some(dl_dir) = setting.get("download.savePath").and_then(|v| v.as_str()) {
                        if !dl_dir.trim().is_empty() {
                            current.download_dir = dl_dir.to_string();
                        }
                    }
                    if let Some(enable_proxy) = setting.get("network.proxy.enable").and_then(|v| v.as_bool()) {
                        if enable_proxy {
                            let host = setting.get("network.proxy.host").and_then(|v| v.as_str()).unwrap_or("");
                            let port = setting.get("network.proxy.port").and_then(|v| v.as_str()).unwrap_or("");
                            if !host.is_empty() && !port.is_empty() {
                                current.proxy_url = Some(format!("http://{host}:{port}"));
                            }
                        }
                    }
                    if let Some(sync_host) = setting.get("sync.client.host").and_then(|v| v.as_str()) {
                        if !sync_host.trim().is_empty() {
                            current.sync_server_url = Some(sync_host.to_string());
                        }
                    }

                    engine.update_settings(&current)?;
                    report.settings_imported = true;
                }
            }
        }
    }

    // 2. Import custom user APIs from user_api.json
    let user_api_path = legacy_dir.join("user_api.json");
    if user_api_path.is_file() {
        if let Ok(raw) = std::fs::read_to_string(&user_api_path) {
            if let Ok(val) = serde_json::from_str::<serde_json::Value>(&raw) {
                if let Some(apis) = val.get("userApis").and_then(|v| v.as_array()) {
                    let mut id_to_activate: Option<String> = None;
                    for api in apis {
                        let legacy_id = api.get("id").and_then(|v| v.as_str()).unwrap_or("");
                        let name = api.get("name").and_then(|v| v.as_str()).unwrap_or("导入的音源");
                        let desc = api.get("description").and_then(|v| v.as_str()).unwrap_or("");
                        let author = api.get("author").and_then(|v| v.as_str()).unwrap_or("");
                        let homepage = api.get("homepage").and_then(|v| v.as_str()).unwrap_or("");
                        let version = api.get("version").and_then(|v| v.as_str()).unwrap_or("1.0.0");
                        let raw_script = api.get("script").and_then(|v| v.as_str()).unwrap_or("");
                        if raw_script.is_empty() {
                            continue;
                        }

                        let script = if let Some(b64) = raw_script.strip_prefix("gz_") {
                            match base64::engine::general_purpose::STANDARD
                                .decode(b64)
                                .ok()
                                .and_then(|bytes| zlib_inflate(&bytes).ok())
                            {
                                Some(decoded) => String::from_utf8_lossy(&decoded).to_string(),
                                None => continue,
                            }
                        } else {
                            raw_script.to_string()
                        };

                        let new_id = if legacy_id.is_empty() {
                            format!("user_api_{}", uuid::Uuid::new_v4().simple())
                        } else {
                            legacy_id.to_string()
                        };

                        engine.db.save_user_api(&new_id, name, desc, author, homepage, version, &script)?;
                        report.user_apis_imported += 1;

                        if legacy_active_api_id.as_deref() == Some(legacy_id) || id_to_activate.is_none() {
                            id_to_activate = Some(new_id);
                        }
                    }

                    if let Some(aid) = id_to_activate {
                        if let Ok(info) = engine.activate_user_api(&aid).await {
                            report.active_api_name = Some(info.name);
                        }
                    }
                }
            }
        }
    }

    // 3. Import playlists, tracks, and dislikes from lx.data.db (strictly READ-ONLY)
    let db_path = legacy_dir.join("lx.data.db");
    if db_path.is_file() {
        let conn = Connection::open_with_flags(&db_path, OpenFlags::SQLITE_OPEN_READ_ONLY)?;

        // Map legacy playlist ID -> new playlist ID
        let mut list_id_map: HashMap<String, String> = HashMap::new();
        list_id_map.insert("default".into(), DEFAULT_PLAYLIST_ID.into());
        list_id_map.insert("love".into(), LOVE_PLAYLIST_ID.into());

        // Read existing playlists so repeated imports don't duplicate by name
        let existing_playlists = engine.db.list_playlists()?;

        if let Ok(mut stmt) = conn.prepare(
            "SELECT id, name, source, sourceListId FROM my_list ORDER BY position ASC",
        ) {
            if let Ok(rows) = stmt.query_map([], |r| {
                Ok((
                    r.get::<_, String>(0)?,
                    r.get::<_, String>(1)?,
                    r.get::<_, Option<String>>(2)?,
                    r.get::<_, Option<String>>(3)?,
                ))
            }) {
                for row in rows.flatten() {
                    let (old_id, name, src_opt, src_list_id) = row;
                    if let Some(existing) = existing_playlists.iter().find(|p| p.name == name && !p.is_system) {
                        list_id_map.insert(old_id, existing.id.clone());
                    } else {
                        let src = src_opt.as_deref().and_then(MusicSource::from_str_opt);
                        if let Ok(created) = engine.db.create_playlist(&name, src, src_list_id.as_deref()) {
                            list_id_map.insert(old_id, created.id);
                            report.playlists_imported += 1;
                        }
                    }
                }
            }
        }

        // Read track ordering map: (listId, musicInfoId) -> order
        let mut order_map: HashMap<(String, String), i64> = HashMap::new();
        if let Ok(mut stmt) =
            conn.prepare("SELECT listId, musicInfoId, \"order\" FROM my_list_music_info_order")
        {
            if let Ok(rows) = stmt.query_map([], |r| {
                Ok((
                    r.get::<_, String>(0)?,
                    r.get::<_, String>(1)?,
                    r.get::<_, i64>(2)?,
                ))
            }) {
                for (lid, mid, ord) in rows.flatten() {
                    order_map.insert((lid, mid), ord);
                }
            }
        }

        // Read all tracks grouped by listId
        let mut grouped: HashMap<String, Vec<(i64, MusicTrack)>> = HashMap::new();
        if let Ok(mut stmt) = conn.prepare(
            "SELECT id, listId, name, singer, source, interval, meta FROM my_list_music_info",
        ) {
            if let Ok(rows) = stmt.query_map([], |r| {
                Ok((
                    r.get::<_, String>(0)?,
                    r.get::<_, String>(1)?,
                    r.get::<_, String>(2)?,
                    r.get::<_, String>(3)?,
                    r.get::<_, String>(4)?,
                    r.get::<_, Option<String>>(5)?,
                    r.get::<_, String>(6)?,
                ))
            }) {
                for (id, list_id, name, singer, source_str, interval, meta_json) in rows.flatten() {
                    // Skip defunct legacy sources (xm/bd)
                    let Some(source) = MusicSource::from_str_opt(&source_str) else {
                        continue;
                    };
                    let meta = parse_legacy_meta(&meta_json, &id);
                    let duration_secs = interval.as_deref().and_then(parse_interval_secs);
                    let track = MusicTrack {
                        id: id.clone(),
                        name,
                        singer,
                        source,
                        interval,
                        duration_secs,
                        meta,
                    };
                    let ord = order_map
                        .get(&(list_id.clone(), id))
                        .copied()
                        .unwrap_or(i64::MAX);
                    grouped.entry(list_id).or_default().push((ord, track));
                }
            }
        }

        for (old_list_id, mut items) in grouped {
            let Some(target_pid) = list_id_map.get(&old_list_id) else {
                continue;
            };
            items.sort_by_key(|(ord, _)| *ord);
            let tracks: Vec<MusicTrack> = items.into_iter().map(|(_, t)| t).collect();
            let count = tracks.len() as u32;
            engine.db.add_tracks_to_playlist(target_pid, &tracks, false)?;
            report.tracks_imported += count;
        }

        // Import dislike rules
        if let Ok(mut stmt) = conn.prepare("SELECT type, content FROM dislike_list") {
            if let Ok(rows) = stmt.query_map([], |r| {
                Ok((r.get::<_, String>(0)?, r.get::<_, String>(1)?))
            }) {
                for (_dtype, content) in rows.flatten() {
                    for line in content.lines() {
                        let line = line.trim();
                        if line.is_empty() || line.starts_with('#') {
                            continue;
                        }
                        let (name, singer) = match line.split_once('@') {
                            Some((n, s)) => (
                                (!n.trim().is_empty()).then(|| n.trim().to_string()),
                                (!s.trim().is_empty()).then(|| s.trim().to_string()),
                            ),
                            None => (Some(line.to_string()), None),
                        };
                        if engine.db.add_dislike_rule(name.as_deref(), singer.as_deref()).is_ok() {
                            report.dislikes_imported += 1;
                        }
                    }
                }
            }
        };
    }

    // 4. Import search history from data.json
    let data_path = legacy_dir.join("data.json");
    if data_path.is_file() {
        if let Ok(raw) = std::fs::read_to_string(&data_path) {
            if let Ok(val) = serde_json::from_str::<serde_json::Value>(&raw) {
                if let Some(arr) = val.get("searchHistoryList").and_then(|v| v.as_array()) {
                    for item in arr.iter().rev() {
                        if let Some(kw) = item.as_str() {
                            let _ = engine.db.add_search_history(kw);
                        }
                    }
                }
            }
        }
    }

    Ok(report)
}

fn parse_interval_secs(interval: &str) -> Option<u32> {
    let parts: Vec<u32> = interval
        .split(':')
        .filter_map(|p| p.trim().parse().ok())
        .collect();
    match parts.as_slice() {
        [m, s] => Some(m * 60 + s),
        [h, m, s] => Some(h * 3600 + m * 60 + s),
        _ => None,
    }
}

fn parse_legacy_meta(meta_json: &str, fallback_id: &str) -> MusicMeta {
    let val: serde_json::Value = serde_json::from_str(meta_json).unwrap_or(serde_json::Value::Null);
    let str_field = |k: &str| -> Option<String> {
        val.get(k).and_then(|v| {
            v.as_str()
                .map(|s| s.to_string())
                .or_else(|| v.as_u64().map(|n| n.to_string()))
                .or_else(|| v.as_i64().map(|n| n.to_string()))
        })
    };

    let mut qualities = Vec::new();
    if let Some(arr) = val.get("qualitys").and_then(|v| v.as_array()) {
        for q in arr {
            if let Some(t) = q.get("type").and_then(|v| v.as_str()).and_then(Quality::from_str_opt) {
                qualities.push(QualityOption {
                    quality: t,
                    size: q.get("size").and_then(|v| v.as_str()).map(|s| s.to_string()),
                    hash: q.get("hash").and_then(|v| v.as_str()).map(|s| s.to_string()),
                });
            }
        }
    }

    MusicMeta {
        song_id: str_field("songId").unwrap_or_else(|| fallback_id.to_string()),
        album_id: str_field("albumId"),
        album_name: str_field("albumName").unwrap_or_default(),
        pic_url: str_field("picUrl").filter(|s| !s.is_empty()),
        qualities,
        hash: str_field("hash"),
        album_audio_id: str_field("albumAudioId"),
        str_media_mid: str_field("strMediaMid"),
        album_mid: str_field("albumMid"),
        copyright_id: str_field("copyrightId"),
        lrc_url: str_field("lrcUrl"),
        file_path: str_field("filePath"),
        ext: str_field("ext"),
    }
}
