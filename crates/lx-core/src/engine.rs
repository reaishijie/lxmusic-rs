use crate::db::{Database, DEFAULT_PLAYLIST_ID, LOVE_PLAYLIST_ID};
use crate::downloader::DownloadManager;
use crate::error::{LxError, LxResult};
use crate::http::HttpClient;
use crate::local::scan_local_directory;
use crate::models::{
    AppSettings, DislikeRule, DownloadStatus, DownloadTask, LeaderboardBoard, LeaderboardDetail,
    LyricBundle, MusicSource, MusicTrack, Playlist, Quality, ResolvedAudioUrl, SearchResult,
    SongListDetail, SongListPage, SongListTag, UserApiInfo,
};
use crate::sources;
use crate::sync;
use crate::user_api::{parse_script_header, UserApiRuntime};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

/// Top-level facade orchestrating all LX Music Me core features.
pub struct LxMusicEngine {
    pub db: Arc<Database>,
    pub http: Arc<HttpClient>,
    pub user_api: Arc<UserApiRuntime>,
    pub downloader: Arc<DownloadManager>,
    pub sync_server: Arc<Mutex<sync::SyncServerState>>,
    pub data_dir: PathBuf,
}

impl LxMusicEngine {
    pub fn new(data_dir: impl AsRef<Path>) -> LxResult<Self> {
        let data_dir = data_dir.as_ref().to_path_buf();
        std::fs::create_dir_all(&data_dir)?;
        let db_path = data_dir.join("lx_music_me.sqlite3");
        let db = Arc::new(Database::open(&db_path)?);
        let settings = db.load_settings()?;
        let http = Arc::new(HttpClient::new(settings.proxy_url.as_deref())?);
        let user_api = Arc::new(UserApiRuntime::new(http.clone()));
        let downloader = Arc::new(DownloadManager::new(
            db.clone(),
            http.clone(),
            settings.max_concurrent_downloads as usize,
        ));

        Ok(Self {
            db,
            http,
            user_api,
            downloader,
            sync_server: Arc::new(Mutex::new(sync::SyncServerState::new())),
            data_dir,
        })
    }

    /// Initialize active custom source script if one was previously enabled.
    pub async fn init_active_user_api(&self) -> LxResult<Option<UserApiInfo>> {
        let apis = self.db.list_user_apis()?;
        if let Some(active) = apis.into_iter().find(|a| a.enabled) {
            return self.activate_user_api(&active.id).await.map(Some);
        }
        Ok(None)
    }

    // ==================== Search ====================

    pub async fn search(
        &self,
        source: &str,
        keyword: &str,
        page: u32,
        limit: u32,
    ) -> LxResult<SearchResult> {
        let _ = self.db.add_search_history(keyword);
        let mut res = if source == "all" {
            sources::search_all(&self.http, keyword, page, limit).await?
        } else {
            let src = MusicSource::from_str_opt(source)
                .ok_or_else(|| LxError::InvalidInput(format!("Unknown source: {source}")))?;
            sources::search_single(&self.http, src, keyword, page, limit).await?
        };
        // Filter out disliked tracks
        res.tracks
            .retain(|t| !self.db.is_disliked(t).unwrap_or(false));
        Ok(res)
    }

    pub async fn hot_search(&self, source: MusicSource) -> LxResult<Vec<String>> {
        sources::hot_search(&self.http, source).await
    }

    pub async fn search_tips(&self, source: MusicSource, keyword: &str) -> LxResult<Vec<String>> {
        sources::search_tips(&self.http, source, keyword).await
    }

    pub fn search_history(&self, limit: u32) -> LxResult<Vec<String>> {
        self.db.list_search_history(limit)
    }

    pub fn clear_search_history(&self) -> LxResult<()> {
        self.db.clear_search_history()
    }

    // ==================== Leaderboards & Song Lists ====================

    pub fn leaderboard_boards(&self, source: MusicSource) -> Vec<LeaderboardBoard> {
        sources::leaderboard_boards(source)
    }

    pub async fn leaderboard_detail(
        &self,
        source: MusicSource,
        bang_id: &str,
        page: u32,
        limit: u32,
    ) -> LxResult<LeaderboardDetail> {
        sources::leaderboard_detail(&self.http, source, bang_id, page, limit).await
    }

    pub fn song_list_tags(&self, source: MusicSource) -> Vec<SongListTag> {
        sources::song_list_tags(source)
    }

    pub async fn song_list_page(
        &self,
        source: MusicSource,
        tag_id: &str,
        sort: &str,
        page: u32,
        limit: u32,
    ) -> LxResult<SongListPage> {
        sources::song_list_page(&self.http, source, tag_id, sort, page, limit).await
    }

    pub async fn song_list_detail(
        &self,
        source: MusicSource,
        list_id: &str,
        page: u32,
        limit: u32,
    ) -> LxResult<SongListDetail> {
        sources::song_list_detail(&self.http, source, list_id, page, limit).await
    }

    // ==================== Audio URL Resolution & Auto Source Switch ====================

    /// Resolve a playable URL (or local file:// path) with quality fallback and automatic cross-source fallback.
    pub async fn resolve_audio_url(
        &self,
        track: &MusicTrack,
        preferred_quality: Option<Quality>,
    ) -> LxResult<ResolvedAudioUrl> {
        // Local file shortcut (explicit file_path on track)
        if let Some(ref fp) = track.meta.file_path {
            if !fp.is_empty() && std::path::Path::new(fp).exists() {
                return Ok(ResolvedAudioUrl {
                    url: format!("file://{fp}"),
                    quality: Quality::Flac,
                    source: track.source,
                    matched_track: None,
                    from_cache: true,
                });
            }
            if track.source == MusicSource::Local {
                return Err(LxError::NotFound(format!("本地音频文件不存在: {fp}")));
            }
        } else if track.source == MusicSource::Local {
            return Err(LxError::NotFound("Local file path missing".into()));
        }

        // Prefer already-downloaded local file if available (instant offline playback)
        if let Ok(downloads) = self.db.list_download_tasks() {
            if let Some(done) = downloads.into_iter().find(|d| {
                d.status == DownloadStatus::Completed
                    && d.track.id == track.id
                    && !d.file_path.is_empty()
                    && std::path::Path::new(&d.file_path).exists()
            }) {
                return Ok(ResolvedAudioUrl {
                    url: format!("file://{}", done.file_path),
                    quality: done.quality,
                    source: track.source,
                    matched_track: None,
                    from_cache: true,
                });
            }
        }

        let settings = self.db.load_settings()?;
        let pref = preferred_quality.unwrap_or(settings.preferred_quality);
        let cache_key = format!("{}_{}", track.id, pref.as_str());

        if let Some((url, quality, source, matched_track)) = self.db.get_cached_url(&cache_key)? {
            return Ok(ResolvedAudioUrl {
                url,
                quality,
                source,
                matched_track,
                from_cache: true,
            });
        }

        // 1. Try primary track through active custom source script with quality fallback
        if let Ok((url, used_q)) = self.try_user_api_for_track(track, &pref).await {
            let _ = self
                .db
                .save_cached_url(&cache_key, &url, &used_q, track.source, None, 1800);
            return Ok(ResolvedAudioUrl {
                url,
                quality: used_q,
                source: track.source,
                matched_track: None,
                from_cache: false,
            });
        }

        // 2. Auto-switch to other platforms if enabled
        if settings.auto_switch_source {
            let candidates = sources::find_other_sources(&self.http, track).await;
            for cand in candidates {
                if let Ok((url, used_q)) = self.try_user_api_for_track(&cand, &pref).await {
                    let _ = self.db.save_cached_url(
                        &cache_key,
                        &url,
                        &used_q,
                        cand.source,
                        Some(&cand),
                        1800,
                    );
                    return Ok(ResolvedAudioUrl {
                        url,
                        quality: used_q,
                        source: cand.source,
                        matched_track: Some(cand),
                        from_cache: false,
                    });
                }
            }
        }

        Err(LxError::UserApi(
            "无法获取播放链接：请先在「设置 -> 自定义音源」中导入并启用有效的 LX Music 自定义音源脚本".into(),
        ))
    }

    async fn try_user_api_for_track(
        &self,
        track: &MusicTrack,
        pref: &Quality,
    ) -> LxResult<(String, Quality)> {
        let mut last_err = LxError::UserApi("No quality matched".into());
        for q in pref.fallback_chain() {
            match self.user_api.request_music_url(track, &q).await {
                Ok(url) => return Ok((url, q)),
                Err(e) => last_err = e,
            }
        }
        Err(last_err)
    }

    // ==================== Lyrics & Cover ====================

    pub async fn get_lyric(&self, track: &MusicTrack) -> LxResult<LyricBundle> {
        if let Some(cached) = self.db.get_cached_lyric(&track.id)? {
            return Ok(cached);
        }
        let bundle = sources::get_lyric(&self.http, track).await?;
        let _ = self.db.save_cached_lyric(&track.id, &bundle);
        Ok(bundle)
    }

    pub async fn get_pic(&self, track: &MusicTrack) -> LxResult<String> {
        sources::get_pic(&self.http, track).await
    }

    // ==================== Custom User API Management ====================

    pub async fn import_user_api_script(&self, script: &str) -> LxResult<UserApiInfo> {
        let meta = parse_script_header(script)?;
        let id = format!("user_api_{}", uuid::Uuid::new_v4().simple());
        self.db.save_user_api(
            &id,
            &meta.name,
            &meta.description,
            &meta.author,
            &meta.homepage,
            &meta.version,
            script,
        )?;
        self.activate_user_api(&id).await
    }

    pub async fn import_user_api_from_url(&self, url: &str) -> LxResult<UserApiInfo> {
        let script = self.http.get_text(url, None).await?;
        self.import_user_api_script(&script).await
    }

    pub async fn activate_user_api(&self, id: &str) -> LxResult<UserApiInfo> {
        let (mut info, script) = self
            .db
            .get_user_api_script(id)?
            .ok_or_else(|| LxError::NotFound(format!("User API {id} not found")))?;

        let caps = self.user_api.load_script(info.clone(), script).await?;
        self.db.set_active_user_api(Some(id))?;
        let mut settings = self.db.load_settings()?;
        settings.active_user_api_id = Some(id.to_string());
        self.db.save_settings(&settings)?;

        info.enabled = true;
        info.capabilities = caps;
        info.status_message = Some("初始化成功".into());
        Ok(info)
    }

    pub async fn list_user_apis(&self) -> LxResult<Vec<UserApiInfo>> {
        let mut list = self.db.list_user_apis()?;
        let active_caps = self.user_api.active_capabilities().await;
        for api in &mut list {
            if api.enabled {
                api.capabilities = active_caps.clone();
            }
        }
        Ok(list)
    }

    pub async fn delete_user_api(&self, id: &str) -> LxResult<()> {
        let list = self.db.list_user_apis()?;
        if list.iter().any(|a| a.id == id && a.enabled) {
            self.user_api.unload().await;
        }
        self.db.delete_user_api(id)
    }

    // ==================== Playlists & Local Music ====================

    pub fn list_playlists(&self) -> LxResult<Vec<Playlist>> {
        self.db.list_playlists()
    }

    pub fn create_playlist(&self, name: &str) -> LxResult<Playlist> {
        self.db.create_playlist(name, None, None)
    }

    pub fn rename_playlist(&self, id: &str, new_name: &str) -> LxResult<()> {
        self.db.rename_playlist(id, new_name)
    }

    pub fn delete_playlist(&self, id: &str) -> LxResult<()> {
        self.db.delete_playlist(id)
    }

    pub fn reorder_playlists(&self, ordered_ids: &[String]) -> LxResult<()> {
        self.db.reorder_playlists(ordered_ids)
    }

    pub fn reorder_playlist_tracks(
        &self,
        playlist_id: &str,
        ordered_track_ids: &[String],
    ) -> LxResult<()> {
        self.db
            .reorder_playlist_tracks(playlist_id, ordered_track_ids)
    }

    pub fn get_playlist_tracks(&self, playlist_id: &str) -> LxResult<Vec<MusicTrack>> {
        self.db.get_playlist_tracks(playlist_id)
    }

    pub fn add_tracks_to_playlist(
        &self,
        playlist_id: &str,
        tracks: &[MusicTrack],
        prepend: bool,
    ) -> LxResult<()> {
        self.db.add_tracks_to_playlist(playlist_id, tracks, prepend)
    }

    pub fn remove_tracks_from_playlist(
        &self,
        playlist_id: &str,
        track_ids: &[String],
    ) -> LxResult<()> {
        self.db.remove_tracks_from_playlist(playlist_id, track_ids)
    }

    /// Import an online playlist from NetEase (wy), QQ Music (tx), Kuwo (kw), Kugou (kg), or Migu (mg)
    /// by pasting a share link, share text, short URL, or raw playlist ID.
    pub async fn import_online_playlist(
        &self,
        source_hint: Option<&str>,
        link_or_id: &str,
    ) -> LxResult<Playlist> {
        let input = link_or_id.trim();
        if input.is_empty() {
            return Err(LxError::InvalidInput("请输入歌单链接或歌单 ID".into()));
        }

        let (source, list_id) = self.parse_online_playlist_input(source_hint, input).await?;

        // Fetch first page to get playlist metadata & initial tracks
        let first = sources::song_list_detail(&self.http, source, &list_id, 1, 100).await?;
        let mut all_tracks = first.tracks;
        let total = first.total as usize;

        // Paginate up to 10 pages (1000 tracks) for larger playlists
        if all_tracks.len() < total && !all_tracks.is_empty() {
            let mut seen: std::collections::HashSet<String> =
                all_tracks.iter().map(|t| t.id.clone()).collect();
            for page in 2..=10u32 {
                if all_tracks.len() >= total {
                    break;
                }
                match sources::song_list_detail(&self.http, source, &list_id, page, 100).await {
                    Ok(next) => {
                        if next.tracks.is_empty() {
                            break;
                        }
                        let mut added = 0usize;
                        for t in next.tracks {
                            if seen.insert(t.id.clone()) {
                                all_tracks.push(t);
                                added += 1;
                            }
                        }
                        if added == 0 {
                            break;
                        }
                    }
                    Err(_) => break,
                }
            }
        }

        if all_tracks.is_empty() {
            return Err(LxError::NotFound(format!(
                "未能从 {} 获取到歌单歌曲（ID: {}），请检查链接是否公开可见",
                source.display_name(),
                list_id
            )));
        }

        let name = if first.info.name.trim().is_empty() {
            format!("{}歌单 {}", source.display_name(), list_id)
        } else {
            first.info.name.trim().to_string()
        };

        let mut playlist = self.db.create_playlist(&name, Some(source), Some(&list_id))?;
        self.db
            .add_tracks_to_playlist(&playlist.id, &all_tracks, false)?;
        playlist.track_count = all_tracks.len() as u32;
        Ok(playlist)
    }

    async fn parse_online_playlist_input(
        &self,
        source_hint: Option<&str>,
        input: &str,
    ) -> LxResult<(MusicSource, String)> {
        let hint_source = source_hint
            .filter(|s| !s.is_empty() && !s.eq_ignore_ascii_case("auto"))
            .and_then(MusicSource::from_str_opt);

        // Extract first URL if the user pasted share text or a direct link
        let url_re = regex::Regex::new(r"https?://[^\s\u{3000}]+").unwrap();
        if let Some(m) = url_re.find(input) {
            let mut url_str = m
                .as_str()
                .trim_end_matches(|c: char| matches!(c, ')' | ']' | '》' | '）' | ',' | '，' | '。'))
                .to_string();

            // Resolve short links by following HTTP redirects
            let lower = url_str.to_lowercase();
            let is_short = lower.contains("163cn.tv")
                || lower.contains("c6.y.qq.com")
                || lower.contains("c.y.qq.com/base/fcgi-bin/u")
                || lower.contains("t1.kugou.com")
                || lower.contains("t2.kugou.com")
                || lower.contains("t3.kugou.com")
                || lower.contains("t4.kugou.com")
                || lower.contains("c.musicapp.migu.cn");

            if is_short {
                if let Ok(resp) = self.http.inner().get(&url_str).send().await {
                    url_str = resp.url().as_str().to_string();
                }
            }

            if let Some(parsed) = extract_source_and_id_from_url(&url_str, hint_source) {
                return Ok(parsed);
            }
            return Err(LxError::InvalidInput(format!(
                "无法从链接中识别平台或歌单 ID：{url_str}"
            )));
        }

        // Pure ID input
        let cleaned = input.trim().to_string();
        let src = hint_source.ok_or_else(|| {
            LxError::InvalidInput("输入纯歌单 ID 时，请先选择对应的音乐平台".into())
        })?;
        Ok((src, cleaned))
    }

    pub fn toggle_love(&self, track: &MusicTrack) -> LxResult<bool> {
        if self.db.is_track_in_playlist(LOVE_PLAYLIST_ID, &track.id)? {
            self.db
                .remove_tracks_from_playlist(LOVE_PLAYLIST_ID, &[track.id.clone()])?;
            Ok(false)
        } else {
            self.db
                .add_tracks_to_playlist(LOVE_PLAYLIST_ID, std::slice::from_ref(track), true)?;
            Ok(true)
        }
    }

    pub fn is_loved(&self, track_id: &str) -> LxResult<bool> {
        self.db.is_track_in_playlist(LOVE_PLAYLIST_ID, track_id)
    }

    pub fn import_local_folder(&self, folder_path: &str, target_playlist_id: Option<&str>) -> LxResult<u32> {
        let tracks = scan_local_directory(Path::new(folder_path))?;
        let count = tracks.len() as u32;
        let pid = target_playlist_id.unwrap_or(DEFAULT_PLAYLIST_ID);
        self.db.add_tracks_to_playlist(pid, &tracks, false)?;
        Ok(count)
    }

    pub fn record_play(&self, track: &MusicTrack) -> LxResult<()> {
        self.db.record_play_history(track)
    }

    pub fn play_history(&self, limit: u32) -> LxResult<Vec<MusicTrack>> {
        self.db.list_play_history(limit)
    }

    // ==================== Downloads ====================

    pub async fn start_download(
        &self,
        track: MusicTrack,
        preferred_quality: Option<Quality>,
    ) -> LxResult<DownloadTask> {
        let settings = self.db.load_settings()?;
        let resolved = self.resolve_audio_url(&track, preferred_quality).await?;
        let lyric = self.get_lyric(&track).await.ok();
        self.downloader
            .download_track(track, resolved.url, resolved.quality, lyric, settings)
            .await
    }

    pub fn list_downloads(&self) -> LxResult<Vec<DownloadTask>> {
        self.db.list_download_tasks()
    }

    pub fn delete_download(&self, id: &str) -> LxResult<()> {
        self.db.delete_download_task(id)
    }

    // ==================== Dislike, Settings & Sync ====================

    pub fn add_dislike(&self, name: Option<&str>, singer: Option<&str>) -> LxResult<DislikeRule> {
        self.db.add_dislike_rule(name, singer)
    }

    pub fn list_dislikes(&self) -> LxResult<Vec<DislikeRule>> {
        self.db.list_dislike_rules()
    }

    pub fn delete_dislike(&self, id: i64) -> LxResult<()> {
        self.db.delete_dislike_rule(id)
    }

    pub fn get_settings(&self) -> LxResult<AppSettings> {
        self.db.load_settings()
    }

    pub fn update_settings(&self, settings: &AppSettings) -> LxResult<()> {
        self.http.set_proxy(settings.proxy_url.as_deref())?;
        self.db.save_settings(settings)
    }

    pub fn clear_caches(&self) -> LxResult<()> {
        self.db.clear_caches()
    }

    pub fn export_playlists_json(&self) -> LxResult<String> {
        self.db.export_all_playlists_json()
    }

    pub fn import_playlists_json(&self, json: &str) -> LxResult<u32> {
        self.db.import_playlists_json(json)
    }

    pub async fn run_sync(&self, mode: &str) -> LxResult<String> {
        let settings = self.db.load_settings()?;
        let server = settings
            .sync_server_url
            .filter(|s| !s.trim().is_empty())
            .ok_or_else(|| LxError::InvalidInput("未配置同步服务器地址".into()))?;
        let auth = settings.sync_auth_code.unwrap_or_default();
        sync::sync_with_server(self.db.clone(), &server, &auth, mode).await
    }

    pub async fn start_sync_server(&self, port: u16, auth_code: String) -> LxResult<String> {
        sync::start_sync_server(self.db.clone(), self.sync_server.clone(), port, auth_code).await
    }

    pub fn stop_sync_server(&self) {
        let mut guard = self.sync_server.lock().unwrap();
        guard.stop();
    }

    pub fn sync_server_status(&self) -> Option<String> {
        let guard = self.sync_server.lock().unwrap();
        guard.active_url()
    }

    pub fn detect_legacy_lx_dir(&self) -> Option<String> {
        crate::migrate::detect_default_legacy_dir().map(|p| p.to_string_lossy().to_string())
    }

    pub async fn import_legacy_lx_data(
        &self,
        legacy_dir: Option<&str>,
    ) -> LxResult<crate::migrate::LegacyImportReport> {
        let path_opt = legacy_dir.filter(|s| !s.trim().is_empty()).map(Path::new);
        crate::migrate::import_legacy_lx_desktop(self, path_opt).await
    }

    // ==================== Full Backup & Cloud Restore ====================

    pub fn is_icloud_available(&self) -> bool {
        crate::backup::icloud_backup_path(None).is_ok()
    }

    pub async fn backup_to_target(
        &self,
        target: &crate::backup::CloudBackupTarget,
    ) -> LxResult<String> {
        let snapshot = crate::backup::create_full_snapshot(&self.db)?;
        let json = serde_json::to_string_pretty(&snapshot)?;
        crate::backup::push_backup(&self.http, target, &json).await
    }

    pub async fn restore_from_target(
        &self,
        target: &crate::backup::CloudBackupTarget,
    ) -> LxResult<crate::backup::BackupRestoreSummary> {
        let json = crate::backup::pull_backup(&self.http, target).await?;
        let summary = crate::backup::restore_full_snapshot(&self.db, &json)?;
        // Apply restored proxy setting & reload active custom user API
        if let Ok(settings) = self.db.load_settings() {
            let _ = self.http.set_proxy(settings.proxy_url.as_deref());
        }
        let _ = self.init_active_user_api().await;
        Ok(summary)
    }
}

fn extract_source_and_id_from_url(
    url_str: &str,
    hint: Option<MusicSource>,
) -> Option<(MusicSource, String)> {
    let lower = url_str.to_lowercase();
    let detected = if lower.contains("163.com") || lower.contains("163cn.tv") {
        Some(MusicSource::Wy)
    } else if lower.contains("qq.com") {
        Some(MusicSource::Tx)
    } else if lower.contains("kuwo.cn") {
        Some(MusicSource::Kw)
    } else if lower.contains("kugou.com") {
        Some(MusicSource::Kg)
    } else if lower.contains("migu.cn") {
        Some(MusicSource::Mg)
    } else {
        hint
    }?;

    let patterns: &[&str] = match detected {
        MusicSource::Wy => &[
            r"[?&]id=(\d+)",
            r"/playlist/(\d+)",
        ],
        MusicSource::Tx => &[
            r"/playlist/(\d+)",
            r"[?&](?:tid|disstid|id)=(\d+)",
            r"/taoge\.html.*[?&]id=(\d+)",
        ],
        MusicSource::Kw => &[
            r"playlist_detail/(\d+)",
            r"/playlist/(\d+)",
            r"[?&](?:pid|id)=(\d+)",
        ],
        MusicSource::Kg => &[
            r"special/single/(\d+)",
            r"[?&]specialid=(\d+)",
            r"[?&]global_collection_id=([A-Za-z0-9_]+)",
            r"(gcid_[A-Za-z0-9]+)",
            r"[?&]id=([A-Za-z0-9_]+)",
        ],
        MusicSource::Mg => &[
            r"/playlist/(\d+)",
            r"[?&]id=(\d+)",
        ],
        MusicSource::Local => &[],
    };

    for pat in patterns {
        if let Ok(re) = regex::Regex::new(pat) {
            if let Some(caps) = re.captures(url_str) {
                if let Some(id) = caps.get(1) {
                    return Some((detected, id.as_str().to_string()));
                }
            }
        }
    }
    None
}
