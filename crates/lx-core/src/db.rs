use crate::error::{LxError, LxResult};
use crate::models::{
    AppSettings, DislikeRule, DownloadStatus, DownloadTask, LyricBundle, MusicSource, MusicTrack,
    Playlist, Quality, UserApiInfo,
};
use chrono::Utc;
use rusqlite::{params, Connection, OptionalExtension};
use std::path::Path;
use std::sync::Mutex;

pub const DEFAULT_PLAYLIST_ID: &str = "default";
pub const LOVE_PLAYLIST_ID: &str = "love";

pub struct Database {
    conn: Mutex<Connection>,
}

impl Database {
    pub fn open(path: &Path) -> LxResult<Self> {
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)?;
        }
        let conn = Connection::open(path)?;
        conn.execute_batch(
            "PRAGMA journal_mode = WAL;
             PRAGMA synchronous = NORMAL;
             PRAGMA foreign_keys = ON;",
        )?;
        let db = Self {
            conn: Mutex::new(conn),
        };
        db.init_schema()?;
        Ok(db)
    }

    pub fn open_in_memory() -> LxResult<Self> {
        let conn = Connection::open_in_memory()?;
        conn.execute_batch("PRAGMA foreign_keys = ON;")?;
        let db = Self {
            conn: Mutex::new(conn),
        };
        db.init_schema()?;
        Ok(db)
    }

    fn init_schema(&self) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        conn.execute_batch(
            r#"
            CREATE TABLE IF NOT EXISTS playlists (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                is_system INTEGER NOT NULL DEFAULT 0,
                source TEXT,
                source_list_id TEXT,
                position INTEGER NOT NULL DEFAULT 0,
                updated_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS playlist_tracks (
                playlist_id TEXT NOT NULL,
                track_id TEXT NOT NULL,
                position INTEGER NOT NULL,
                track_json TEXT NOT NULL,
                added_at INTEGER NOT NULL,
                PRIMARY KEY (playlist_id, track_id),
                FOREIGN KEY (playlist_id) REFERENCES playlists(id) ON DELETE CASCADE
            );
            CREATE INDEX IF NOT EXISTS idx_playlist_tracks_order
                ON playlist_tracks(playlist_id, position);

            CREATE TABLE IF NOT EXISTS lyric_cache (
                track_id TEXT PRIMARY KEY,
                raw_lyric TEXT NOT NULL,
                raw_tlyric TEXT,
                raw_rlyric TEXT,
                raw_lxlyric TEXT,
                updated_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS url_cache (
                cache_key TEXT PRIMARY KEY,
                url TEXT NOT NULL,
                quality TEXT NOT NULL,
                source TEXT NOT NULL,
                matched_track_json TEXT,
                expires_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS other_source_cache (
                track_id TEXT PRIMARY KEY,
                tracks_json TEXT NOT NULL,
                updated_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS user_apis (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                description TEXT NOT NULL,
                author TEXT NOT NULL,
                homepage TEXT NOT NULL,
                version TEXT NOT NULL,
                script TEXT NOT NULL,
                enabled INTEGER NOT NULL DEFAULT 0,
                created_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS download_tasks (
                id TEXT PRIMARY KEY,
                track_json TEXT NOT NULL,
                quality TEXT NOT NULL,
                status TEXT NOT NULL,
                status_text TEXT NOT NULL,
                downloaded_bytes INTEGER NOT NULL DEFAULT 0,
                total_bytes INTEGER NOT NULL DEFAULT 0,
                file_path TEXT NOT NULL,
                created_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS dislike_rules (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                name TEXT,
                singer TEXT
            );

            CREATE TABLE IF NOT EXISTS search_history (
                keyword TEXT PRIMARY KEY,
                updated_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS play_history (
                track_id TEXT PRIMARY KEY,
                track_json TEXT NOT NULL,
                played_at INTEGER NOT NULL
            );

            CREATE TABLE IF NOT EXISTS settings (
                key TEXT PRIMARY KEY,
                value TEXT NOT NULL
            );
            "#,
        )?;

        let now = Utc::now().timestamp();
        conn.execute(
            "INSERT OR IGNORE INTO playlists (id, name, is_system, position, updated_at) VALUES (?1, ?2, 1, 0, ?3)",
            params![DEFAULT_PLAYLIST_ID, "试听列表", now],
        )?;
        conn.execute(
            "INSERT OR IGNORE INTO playlists (id, name, is_system, position, updated_at) VALUES (?1, ?2, 1, 1, ?3)",
            params![LOVE_PLAYLIST_ID, "我的收藏", now],
        )?;
        Ok(())
    }

    // ==================== Playlists ====================

    pub fn list_playlists(&self) -> LxResult<Vec<Playlist>> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare(
            "SELECT p.id, p.name, p.is_system, p.source, p.source_list_id, p.position, p.updated_at,
                    (SELECT COUNT(*) FROM playlist_tracks pt WHERE pt.playlist_id = p.id) AS cnt
             FROM playlists p
             ORDER BY p.is_system DESC, p.position ASC, p.updated_at ASC",
        )?;
        let rows = stmt.query_map([], |row| {
            let source_str: Option<String> = row.get(3)?;
            Ok(Playlist {
                id: row.get(0)?,
                name: row.get(1)?,
                is_system: row.get::<_, i64>(2)? != 0,
                source: source_str.and_then(|s| MusicSource::from_str_opt(&s)),
                source_list_id: row.get(4)?,
                position: row.get(5)?,
                updated_at: row.get(6)?,
                track_count: row.get::<_, i64>(7)? as u32,
            })
        })?;
        Ok(rows.collect::<Result<Vec<_>, _>>()?)
    }

    pub fn create_playlist(
        &self,
        name: &str,
        source: Option<MusicSource>,
        source_list_id: Option<&str>,
    ) -> LxResult<Playlist> {
        let conn = self.conn.lock().unwrap();
        let id = format!("user_{}", uuid::Uuid::new_v4().simple());
        let now = Utc::now().timestamp();
        let max_pos: i64 = conn
            .query_row("SELECT COALESCE(MAX(position), 1) FROM playlists", [], |r| r.get(0))
            .unwrap_or(1);
        let pos = max_pos + 1;
        conn.execute(
            "INSERT INTO playlists (id, name, is_system, source, source_list_id, position, updated_at)
             VALUES (?1, ?2, 0, ?3, ?4, ?5, ?6)",
            params![
                id,
                name,
                source.map(|s| s.as_str()),
                source_list_id,
                pos,
                now
            ],
        )?;
        Ok(Playlist {
            id,
            name: name.to_string(),
            is_system: false,
            source,
            source_list_id: source_list_id.map(|s| s.to_string()),
            position: pos,
            track_count: 0,
            updated_at: now,
        })
    }

    pub fn rename_playlist(&self, id: &str, new_name: &str) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        let now = Utc::now().timestamp();
        conn.execute(
            "UPDATE playlists SET name = ?1, updated_at = ?2 WHERE id = ?3 AND is_system = 0",
            params![new_name, now, id],
        )?;
        Ok(())
    }

    pub fn delete_playlist(&self, id: &str) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        conn.execute(
            "DELETE FROM playlists WHERE id = ?1 AND is_system = 0",
            params![id],
        )?;
        Ok(())
    }

    pub fn reorder_playlists(&self, ordered_ids: &[String]) -> LxResult<()> {
        let mut conn = self.conn.lock().unwrap();
        let tx = conn.transaction()?;
        for (idx, pid) in ordered_ids.iter().enumerate() {
            tx.execute(
                "UPDATE playlists SET position = ?1 WHERE id = ?2 AND is_system = 0",
                params![(idx as i64) + 2, pid],
            )?;
        }
        tx.commit()?;
        Ok(())
    }

    pub fn get_playlist_tracks(&self, playlist_id: &str) -> LxResult<Vec<MusicTrack>> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare(
            "SELECT track_json FROM playlist_tracks WHERE playlist_id = ?1 ORDER BY position ASC",
        )?;
        let rows = stmt.query_map(params![playlist_id], |row| row.get::<_, String>(0))?;
        let mut tracks = Vec::new();
        for json_res in rows {
            let json_str = json_res?;
            if let Ok(track) = serde_json::from_str::<MusicTrack>(&json_str) {
                tracks.push(track);
            }
        }
        Ok(tracks)
    }

    pub fn add_tracks_to_playlist(
        &self,
        playlist_id: &str,
        tracks: &[MusicTrack],
        prepend: bool,
    ) -> LxResult<()> {
        let mut conn = self.conn.lock().unwrap();
        let tx = conn.transaction()?;
        let now = Utc::now().timestamp();

        if prepend {
            let shift = tracks.len() as i64;
            tx.execute(
                "UPDATE playlist_tracks SET position = position + ?1 WHERE playlist_id = ?2",
                params![shift, playlist_id],
            )?;
            for (idx, track) in tracks.iter().enumerate() {
                let json = serde_json::to_string(track)?;
                tx.execute(
                    "INSERT OR REPLACE INTO playlist_tracks (playlist_id, track_id, position, track_json, added_at)
                     VALUES (?1, ?2, ?3, ?4, ?5)",
                    params![playlist_id, track.id, idx as i64, json, now],
                )?;
            }
        } else {
            let max_pos: i64 = tx
                .query_row(
                    "SELECT COALESCE(MAX(position), -1) FROM playlist_tracks WHERE playlist_id = ?1",
                    params![playlist_id],
                    |r| r.get(0),
                )
                .unwrap_or(-1);
            for (idx, track) in tracks.iter().enumerate() {
                let json = serde_json::to_string(track)?;
                tx.execute(
                    "INSERT OR IGNORE INTO playlist_tracks (playlist_id, track_id, position, track_json, added_at)
                     VALUES (?1, ?2, ?3, ?4, ?5)",
                    params![playlist_id, track.id, max_pos + 1 + idx as i64, json, now],
                )?;
            }
        }

        tx.execute(
            "UPDATE playlists SET updated_at = ?1 WHERE id = ?2",
            params![now, playlist_id],
        )?;
        tx.commit()?;
        Ok(())
    }

    pub fn remove_tracks_from_playlist(
        &self,
        playlist_id: &str,
        track_ids: &[String],
    ) -> LxResult<()> {
        let mut conn = self.conn.lock().unwrap();
        let tx = conn.transaction()?;
        for tid in track_ids {
            tx.execute(
                "DELETE FROM playlist_tracks WHERE playlist_id = ?1 AND track_id = ?2",
                params![playlist_id, tid],
            )?;
        }
        let now = Utc::now().timestamp();
        tx.execute(
            "UPDATE playlists SET updated_at = ?1 WHERE id = ?2",
            params![now, playlist_id],
        )?;
        tx.commit()?;
        Ok(())
    }

    pub fn reorder_playlist_tracks(
        &self,
        playlist_id: &str,
        ordered_track_ids: &[String],
    ) -> LxResult<()> {
        let mut conn = self.conn.lock().unwrap();
        let tx = conn.transaction()?;
        for (idx, tid) in ordered_track_ids.iter().enumerate() {
            tx.execute(
                "UPDATE playlist_tracks SET position = ?1 WHERE playlist_id = ?2 AND track_id = ?3",
                params![idx as i64, playlist_id, tid],
            )?;
        }
        tx.commit()?;
        Ok(())
    }

    pub fn is_track_in_playlist(&self, playlist_id: &str, track_id: &str) -> LxResult<bool> {
        let conn = self.conn.lock().unwrap();
        let exists: Option<i64> = conn
            .query_row(
                "SELECT 1 FROM playlist_tracks WHERE playlist_id = ?1 AND track_id = ?2",
                params![playlist_id, track_id],
                |r| r.get(0),
            )
            .optional()?;
        Ok(exists.is_some())
    }

    pub fn clear_playlist(&self, playlist_id: &str) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        conn.execute(
            "DELETE FROM playlist_tracks WHERE playlist_id = ?1",
            params![playlist_id],
        )?;
        Ok(())
    }

    // ==================== Lyric & URL Cache ====================

    pub fn get_cached_lyric(&self, track_id: &str) -> LxResult<Option<LyricBundle>> {
        let conn = self.conn.lock().unwrap();
        let row = conn
            .query_row(
                "SELECT raw_lyric, raw_tlyric, raw_rlyric, raw_lxlyric FROM lyric_cache WHERE track_id = ?1",
                params![track_id],
                |r| {
                    Ok((
                        r.get::<_, String>(0)?,
                        r.get::<_, Option<String>>(1)?,
                        r.get::<_, Option<String>>(2)?,
                        r.get::<_, Option<String>>(3)?,
                    ))
                },
            )
            .optional()?;
        Ok(row.map(|(lrc, tlrc, rlrc, lxlrc)| {
            crate::lyric::parse_lyric_bundle(&lrc, tlrc.as_deref(), rlrc.as_deref(), lxlrc.as_deref())
        }))
    }

    pub fn save_cached_lyric(&self, track_id: &str, bundle: &LyricBundle) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        let now = Utc::now().timestamp();
        conn.execute(
            "INSERT OR REPLACE INTO lyric_cache (track_id, raw_lyric, raw_tlyric, raw_rlyric, raw_lxlyric, updated_at)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
            params![
                track_id,
                bundle.raw_lyric,
                bundle.raw_tlyric,
                bundle.raw_rlyric,
                bundle.raw_lxlyric,
                now
            ],
        )?;
        Ok(())
    }

    pub fn get_cached_url(
        &self,
        cache_key: &str,
    ) -> LxResult<Option<(String, Quality, MusicSource, Option<MusicTrack>)>> {
        let conn = self.conn.lock().unwrap();
        let now = Utc::now().timestamp();
        let row = conn
            .query_row(
                "SELECT url, quality, source, matched_track_json FROM url_cache WHERE cache_key = ?1 AND expires_at > ?2",
                params![cache_key, now],
                |r| {
                    Ok((
                        r.get::<_, String>(0)?,
                        r.get::<_, String>(1)?,
                        r.get::<_, String>(2)?,
                        r.get::<_, Option<String>>(3)?,
                    ))
                },
            )
            .optional()?;
        Ok(row.and_then(|(url, q, s, matched)| {
            let quality = Quality::from_str_opt(&q)?;
            let source = MusicSource::from_str_opt(&s)?;
            let matched_track = matched.and_then(|j| serde_json::from_str(&j).ok());
            Some((url, quality, source, matched_track))
        }))
    }

    pub fn save_cached_url(
        &self,
        cache_key: &str,
        url: &str,
        quality: &Quality,
        source: MusicSource,
        matched_track: Option<&MusicTrack>,
        ttl_secs: i64,
    ) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        let expires_at = Utc::now().timestamp() + ttl_secs;
        let matched_json = matched_track.and_then(|t| serde_json::to_string(t).ok());
        conn.execute(
            "INSERT OR REPLACE INTO url_cache (cache_key, url, quality, source, matched_track_json, expires_at)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
            params![
                cache_key,
                url,
                quality.as_str(),
                source.as_str(),
                matched_json,
                expires_at
            ],
        )?;
        Ok(())
    }

    pub fn clear_caches(&self) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        conn.execute_batch(
            "DELETE FROM url_cache;
             DELETE FROM lyric_cache;
             DELETE FROM other_source_cache;",
        )?;
        Ok(())
    }

    // ==================== User APIs ====================

    pub fn save_user_api(
        &self,
        id: &str,
        name: &str,
        description: &str,
        author: &str,
        homepage: &str,
        version: &str,
        script: &str,
    ) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        let now = Utc::now().timestamp();
        conn.execute(
            "INSERT OR REPLACE INTO user_apis (id, name, description, author, homepage, version, script, enabled, created_at)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, 0, ?8)",
            params![id, name, description, author, homepage, version, script, now],
        )?;
        Ok(())
    }

    pub fn list_user_apis(&self) -> LxResult<Vec<UserApiInfo>> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare(
            "SELECT id, name, description, author, homepage, version, enabled FROM user_apis ORDER BY created_at DESC",
        )?;
        let rows = stmt.query_map([], |r| {
            Ok(UserApiInfo {
                id: r.get(0)?,
                name: r.get(1)?,
                description: r.get(2)?,
                author: r.get(3)?,
                homepage: r.get(4)?,
                version: r.get(5)?,
                enabled: r.get::<_, i64>(6)? != 0,
                status_message: None,
                capabilities: Vec::new(),
            })
        })?;
        Ok(rows.collect::<Result<Vec<_>, _>>()?)
    }

    pub fn get_user_api_script(&self, id: &str) -> LxResult<Option<(UserApiInfo, String)>> {
        let conn = self.conn.lock().unwrap();
        let row = conn
            .query_row(
                "SELECT id, name, description, author, homepage, version, enabled, script FROM user_apis WHERE id = ?1",
                params![id],
                |r| {
                    let info = UserApiInfo {
                        id: r.get(0)?,
                        name: r.get(1)?,
                        description: r.get(2)?,
                        author: r.get(3)?,
                        homepage: r.get(4)?,
                        version: r.get(5)?,
                        enabled: r.get::<_, i64>(6)? != 0,
                        status_message: None,
                        capabilities: Vec::new(),
                    };
                    let script: String = r.get(7)?;
                    Ok((info, script))
                },
            )
            .optional()?;
        Ok(row)
    }

    pub fn set_active_user_api(&self, id: Option<&str>) -> LxResult<()> {
        let mut conn = self.conn.lock().unwrap();
        let tx = conn.transaction()?;
        tx.execute("UPDATE user_apis SET enabled = 0", [])?;
        if let Some(target_id) = id {
            tx.execute(
                "UPDATE user_apis SET enabled = 1 WHERE id = ?1",
                params![target_id],
            )?;
        }
        tx.commit()?;
        Ok(())
    }

    pub fn delete_user_api(&self, id: &str) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        conn.execute("DELETE FROM user_apis WHERE id = ?1", params![id])?;
        Ok(())
    }

    // ==================== Downloads ====================

    pub fn upsert_download_task(&self, task: &DownloadTask) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        let track_json = serde_json::to_string(&task.track)?;
        let status_str = serde_json::to_string(&task.status)?;
        conn.execute(
            "INSERT OR REPLACE INTO download_tasks
             (id, track_json, quality, status, status_text, downloaded_bytes, total_bytes, file_path, created_at)
             VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9)",
            params![
                task.id,
                track_json,
                task.quality.as_str(),
                status_str,
                task.status_text,
                task.downloaded_bytes as i64,
                task.total_bytes as i64,
                task.file_path,
                task.created_at
            ],
        )?;
        Ok(())
    }

    pub fn list_download_tasks(&self) -> LxResult<Vec<DownloadTask>> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare(
            "SELECT id, track_json, quality, status, status_text, downloaded_bytes, total_bytes, file_path, created_at
             FROM download_tasks ORDER BY created_at DESC",
        )?;
        let rows = stmt.query_map([], |r| {
            let track_json: String = r.get(1)?;
            let quality_str: String = r.get(2)?;
            let status_str: String = r.get(3)?;
            Ok((
                r.get::<_, String>(0)?,
                track_json,
                quality_str,
                status_str,
                r.get::<_, String>(4)?,
                r.get::<_, i64>(5)? as u64,
                r.get::<_, i64>(6)? as u64,
                r.get::<_, String>(7)?,
                r.get::<_, i64>(8)?,
            ))
        })?;

        let mut tasks = Vec::new();
        for row in rows {
            let (id, tj, qs, ss, st, dl, tot, fp, ca) = row?;
            let Ok(track) = serde_json::from_str::<MusicTrack>(&tj) else {
                continue;
            };
            let quality = Quality::from_str_opt(&qs).unwrap_or(Quality::Mp3_320);
            let status = serde_json::from_str::<DownloadStatus>(&ss).unwrap_or(DownloadStatus::Failed);
            tasks.push(DownloadTask {
                id,
                track,
                quality,
                status,
                status_text: st,
                downloaded_bytes: dl,
                total_bytes: tot,
                file_path: fp,
                created_at: ca,
            });
        }
        Ok(tasks)
    }

    pub fn delete_download_task(&self, id: &str) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        conn.execute("DELETE FROM download_tasks WHERE id = ?1", params![id])?;
        Ok(())
    }

    // ==================== Dislike Rules ====================

    pub fn add_dislike_rule(&self, name: Option<&str>, singer: Option<&str>) -> LxResult<DislikeRule> {
        let conn = self.conn.lock().unwrap();
        conn.execute(
            "INSERT INTO dislike_rules (name, singer) VALUES (?1, ?2)",
            params![name, singer],
        )?;
        let id = conn.last_insert_rowid();
        Ok(DislikeRule {
            id,
            name: name.map(|s| s.to_string()),
            singer: singer.map(|s| s.to_string()),
        })
    }

    pub fn list_dislike_rules(&self) -> LxResult<Vec<DislikeRule>> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare("SELECT id, name, singer FROM dislike_rules ORDER BY id DESC")?;
        let rows = stmt.query_map([], |r| {
            Ok(DislikeRule {
                id: r.get(0)?,
                name: r.get(1)?,
                singer: r.get(2)?,
            })
        })?;
        Ok(rows.collect::<Result<Vec<_>, _>>()?)
    }

    pub fn delete_dislike_rule(&self, id: i64) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        conn.execute("DELETE FROM dislike_rules WHERE id = ?1", params![id])?;
        Ok(())
    }

    pub fn is_disliked(&self, track: &MusicTrack) -> LxResult<bool> {
        let rules = self.list_dislike_rules()?;
        let name_l = track.name.to_lowercase();
        let singer_l = track.singer.to_lowercase();
        for rule in rules {
            let name_match = rule
                .name
                .as_ref()
                .map(|n| !n.is_empty() && name_l.contains(&n.to_lowercase()))
                .unwrap_or(true);
            let singer_match = rule
                .singer
                .as_ref()
                .map(|s| !s.is_empty() && singer_l.contains(&s.to_lowercase()))
                .unwrap_or(true);
            if (rule.name.is_some() || rule.singer.is_some()) && name_match && singer_match {
                return Ok(true);
            }
        }
        Ok(false)
    }

    // ==================== Search & Play History ====================

    pub fn add_search_history(&self, keyword: &str) -> LxResult<()> {
        let kw = keyword.trim();
        if kw.is_empty() {
            return Ok(());
        }
        let conn = self.conn.lock().unwrap();
        let now = Utc::now().timestamp();
        conn.execute(
            "INSERT OR REPLACE INTO search_history (keyword, updated_at) VALUES (?1, ?2)",
            params![kw, now],
        )?;
        Ok(())
    }

    pub fn list_search_history(&self, limit: u32) -> LxResult<Vec<String>> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare(
            "SELECT keyword FROM search_history ORDER BY updated_at DESC LIMIT ?1",
        )?;
        let rows = stmt.query_map(params![limit], |r| r.get::<_, String>(0))?;
        Ok(rows.collect::<Result<Vec<_>, _>>()?)
    }

    pub fn clear_search_history(&self) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        conn.execute("DELETE FROM search_history", [])?;
        Ok(())
    }

    pub fn record_play_history(&self, track: &MusicTrack) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        let now = Utc::now().timestamp();
        let json = serde_json::to_string(track)?;
        conn.execute(
            "INSERT OR REPLACE INTO play_history (track_id, track_json, played_at) VALUES (?1, ?2, ?3)",
            params![track.id, json, now],
        )?;
        Ok(())
    }

    pub fn list_play_history(&self, limit: u32) -> LxResult<Vec<MusicTrack>> {
        let conn = self.conn.lock().unwrap();
        let mut stmt = conn.prepare(
            "SELECT track_json FROM play_history ORDER BY played_at DESC LIMIT ?1",
        )?;
        let rows = stmt.query_map(params![limit], |r| r.get::<_, String>(0))?;
        let mut out = Vec::new();
        for row in rows {
            if let Ok(t) = serde_json::from_str::<MusicTrack>(&row?) {
                out.push(t);
            }
        }
        Ok(out)
    }

    // ==================== Settings ====================

    pub fn load_settings(&self) -> LxResult<AppSettings> {
        let conn = self.conn.lock().unwrap();
        let val: Option<String> = conn
            .query_row(
                "SELECT value FROM settings WHERE key = 'app_settings'",
                [],
                |r| r.get(0),
            )
            .optional()?;
        match val {
            Some(json) => Ok(serde_json::from_str(&json).unwrap_or_default()),
            None => Ok(AppSettings::default()),
        }
    }

    pub fn save_settings(&self, settings: &AppSettings) -> LxResult<()> {
        let conn = self.conn.lock().unwrap();
        let json = serde_json::to_string(settings)?;
        conn.execute(
            "INSERT OR REPLACE INTO settings (key, value) VALUES ('app_settings', ?1)",
            params![json],
        )?;
        Ok(())
    }

    // ==================== Backup / Export ====================

    pub fn export_all_playlists_json(&self) -> LxResult<String> {
        let playlists = self.list_playlists()?;
        let mut exported = Vec::new();
        for pl in playlists {
            let tracks = self.get_playlist_tracks(&pl.id)?;
            exported.push(serde_json::json!({
                "id": pl.id,
                "name": pl.name,
                "is_system": pl.is_system,
                "source": pl.source,
                "source_list_id": pl.source_list_id,
                "tracks": tracks,
            }));
        }
        Ok(serde_json::to_string_pretty(&serde_json::json!({
            "version": 1,
            "exported_at": Utc::now().timestamp(),
            "playlists": exported
        }))?)
    }

    pub fn import_playlists_json(&self, json_str: &str) -> LxResult<u32> {
        let val: serde_json::Value = serde_json::from_str(json_str)
            .map_err(|e| LxError::InvalidInput(format!("Invalid backup JSON: {e}")))?;
        let arr = val
            .get("playlists")
            .and_then(|v| v.as_array())
            .ok_or_else(|| LxError::InvalidInput("Missing 'playlists' array".into()))?;
        let mut imported_count = 0u32;
        for item in arr {
            let id = item.get("id").and_then(|v| v.as_str()).unwrap_or("");
            let name = item.get("name").and_then(|v| v.as_str()).unwrap_or("导入歌单");
            let tracks: Vec<MusicTrack> = item
                .get("tracks")
                .and_then(|v| serde_json::from_value(v.clone()).ok())
                .unwrap_or_default();

            let target_id = if id == DEFAULT_PLAYLIST_ID || id == LOVE_PLAYLIST_ID {
                id.to_string()
            } else {
                self.create_playlist(name, None, None)?.id
            };
            self.add_tracks_to_playlist(&target_id, &tracks, false)?;
            imported_count += 1;
        }
        Ok(imported_count)
    }
}
