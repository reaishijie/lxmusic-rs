use lx_core::{AppSettings, LxMusicEngine, MusicSource, MusicTrack, Quality};
use std::sync::Arc;

uniffi::setup_scaffolding!();

#[derive(Debug, thiserror::Error, uniffi::Error)]
pub enum FfiError {
    #[error("{msg}")]
    General { msg: String },
}

impl From<lx_core::LxError> for FfiError {
    fn from(e: lx_core::LxError) -> Self {
        FfiError::General { msg: e.to_string() }
    }
}

impl From<serde_json::Error> for FfiError {
    fn from(e: serde_json::Error) -> Self {
        FfiError::General { msg: e.to_string() }
    }
}

#[derive(uniffi::Object)]
pub struct LxEngineHandle {
    engine: Arc<LxMusicEngine>,
}

#[uniffi::export(async_runtime = "tokio")]
impl LxEngineHandle {
    #[uniffi::constructor]
    pub fn new(data_dir: String) -> Result<Arc<Self>, FfiError> {
        let _ = tracing_subscriber::fmt()
            .with_env_filter("lx_core=info,lx_ffi=info")
            .try_init();
        let engine = LxMusicEngine::new(&data_dir)?;
        Ok(Arc::new(Self {
            engine: Arc::new(engine),
        }))
    }

    pub async fn init_active_user_api(&self) -> Result<Option<String>, FfiError> {
        let info = self.engine.init_active_user_api().await?;
        Ok(info.map(|i| serde_json::to_string(&i).unwrap_or_default()))
    }

    // ==================== Search ====================

    pub async fn search(
        &self,
        source: String,
        keyword: String,
        page: u32,
        limit: u32,
    ) -> Result<String, FfiError> {
        let res = self.engine.search(&source, &keyword, page, limit).await?;
        Ok(serde_json::to_string(&res)?)
    }

    pub async fn hot_search(&self, source: String) -> Result<Vec<String>, FfiError> {
        let src = MusicSource::from_str_opt(&source).unwrap_or(MusicSource::Kw);
        Ok(self.engine.hot_search(src).await?)
    }

    pub async fn search_tips(&self, source: String, keyword: String) -> Result<Vec<String>, FfiError> {
        let src = MusicSource::from_str_opt(&source).unwrap_or(MusicSource::Kw);
        Ok(self.engine.search_tips(src, &keyword).await?)
    }

    pub fn search_history(&self, limit: u32) -> Result<Vec<String>, FfiError> {
        Ok(self.engine.search_history(limit)?)
    }

    pub fn clear_search_history(&self) -> Result<(), FfiError> {
        Ok(self.engine.clear_search_history()?)
    }

    // ==================== Leaderboards & Song Lists ====================

    pub fn leaderboard_boards(&self, source: String) -> Result<String, FfiError> {
        let src = MusicSource::from_str_opt(&source).unwrap_or(MusicSource::Kw);
        let boards = self.engine.leaderboard_boards(src);
        Ok(serde_json::to_string(&boards)?)
    }

    pub async fn leaderboard_detail(
        &self,
        source: String,
        bang_id: String,
        page: u32,
        limit: u32,
    ) -> Result<String, FfiError> {
        let src = MusicSource::from_str_opt(&source).unwrap_or(MusicSource::Kw);
        let detail = self
            .engine
            .leaderboard_detail(src, &bang_id, page, limit)
            .await?;
        Ok(serde_json::to_string(&detail)?)
    }

    pub fn song_list_tags(&self, source: String) -> Result<String, FfiError> {
        let src = MusicSource::from_str_opt(&source).unwrap_or(MusicSource::Kw);
        let tags = self.engine.song_list_tags(src);
        Ok(serde_json::to_string(&tags)?)
    }

    pub async fn song_list_page(
        &self,
        source: String,
        tag_id: String,
        sort: String,
        page: u32,
        limit: u32,
    ) -> Result<String, FfiError> {
        let src = MusicSource::from_str_opt(&source).unwrap_or(MusicSource::Kw);
        let res = self
            .engine
            .song_list_page(src, &tag_id, &sort, page, limit)
            .await?;
        Ok(serde_json::to_string(&res)?)
    }

    pub async fn song_list_detail(
        &self,
        source: String,
        list_id: String,
        page: u32,
        limit: u32,
    ) -> Result<String, FfiError> {
        let src = MusicSource::from_str_opt(&source).unwrap_or(MusicSource::Kw);
        let res = self
            .engine
            .song_list_detail(src, &list_id, page, limit)
            .await?;
        Ok(serde_json::to_string(&res)?)
    }

    // ==================== Audio, Lyrics & Cover ====================

    pub async fn resolve_audio_url(
        &self,
        track_json: String,
        preferred_quality: Option<String>,
    ) -> Result<String, FfiError> {
        let track: MusicTrack = serde_json::from_str(&track_json)?;
        let q = preferred_quality.as_deref().and_then(Quality::from_str_opt);
        let resolved = self.engine.resolve_audio_url(&track, q).await?;
        Ok(serde_json::to_string(&resolved)?)
    }

    pub async fn get_lyric(&self, track_json: String) -> Result<String, FfiError> {
        let track: MusicTrack = serde_json::from_str(&track_json)?;
        let bundle = self.engine.get_lyric(&track).await?;
        Ok(serde_json::to_string(&bundle)?)
    }

    pub async fn get_pic(&self, track_json: String) -> Result<String, FfiError> {
        let track: MusicTrack = serde_json::from_str(&track_json)?;
        Ok(self.engine.get_pic(&track).await?)
    }

    // ==================== User APIs ====================

    pub async fn import_user_api_script(&self, script: String) -> Result<String, FfiError> {
        let info = self.engine.import_user_api_script(&script).await?;
        Ok(serde_json::to_string(&info)?)
    }

    pub async fn import_user_api_from_url(&self, url: String) -> Result<String, FfiError> {
        let info = self.engine.import_user_api_from_url(&url).await?;
        Ok(serde_json::to_string(&info)?)
    }

    pub async fn activate_user_api(&self, id: String) -> Result<String, FfiError> {
        let info = self.engine.activate_user_api(&id).await?;
        Ok(serde_json::to_string(&info)?)
    }

    pub async fn list_user_apis(&self) -> Result<String, FfiError> {
        let list = self.engine.list_user_apis().await?;
        Ok(serde_json::to_string(&list)?)
    }

    pub async fn delete_user_api(&self, id: String) -> Result<(), FfiError> {
        Ok(self.engine.delete_user_api(&id).await?)
    }

    // ==================== Playlists & Local Music ====================

    pub fn list_playlists(&self) -> Result<String, FfiError> {
        Ok(serde_json::to_string(&self.engine.list_playlists()?)?)
    }

    pub fn create_playlist(&self, name: String) -> Result<String, FfiError> {
        Ok(serde_json::to_string(&self.engine.create_playlist(&name)?)?)
    }

    pub fn rename_playlist(&self, id: String, new_name: String) -> Result<(), FfiError> {
        Ok(self.engine.rename_playlist(&id, &new_name)?)
    }

    pub fn delete_playlist(&self, id: String) -> Result<(), FfiError> {
        Ok(self.engine.delete_playlist(&id)?)
    }

    pub fn reorder_playlists(&self, ordered_ids: Vec<String>) -> Result<(), FfiError> {
        Ok(self.engine.reorder_playlists(&ordered_ids)?)
    }

    pub fn reorder_playlist_tracks(
        &self,
        playlist_id: String,
        ordered_track_ids: Vec<String>,
    ) -> Result<(), FfiError> {
        Ok(self
            .engine
            .reorder_playlist_tracks(&playlist_id, &ordered_track_ids)?)
    }

    pub fn get_playlist_tracks(&self, playlist_id: String) -> Result<String, FfiError> {
        Ok(serde_json::to_string(&self.engine.get_playlist_tracks(&playlist_id)?)?)
    }

    pub fn add_tracks_to_playlist(
        &self,
        playlist_id: String,
        tracks_json: String,
        prepend: bool,
    ) -> Result<(), FfiError> {
        let tracks: Vec<MusicTrack> = serde_json::from_str(&tracks_json)?;
        Ok(self.engine.add_tracks_to_playlist(&playlist_id, &tracks, prepend)?)
    }

    pub fn remove_tracks_from_playlist(
        &self,
        playlist_id: String,
        track_ids: Vec<String>,
    ) -> Result<(), FfiError> {
        Ok(self.engine.remove_tracks_from_playlist(&playlist_id, &track_ids)?)
    }

    pub async fn import_online_playlist(
        &self,
        source_hint: Option<String>,
        link_or_id: String,
    ) -> Result<String, FfiError> {
        let pl = self
            .engine
            .import_online_playlist(source_hint.as_deref(), &link_or_id)
            .await?;
        Ok(serde_json::to_string(&pl)?)
    }

    pub fn toggle_love(&self, track_json: String) -> Result<bool, FfiError> {
        let track: MusicTrack = serde_json::from_str(&track_json)?;
        Ok(self.engine.toggle_love(&track)?)
    }

    pub fn is_loved(&self, track_id: String) -> Result<bool, FfiError> {
        Ok(self.engine.is_loved(&track_id)?)
    }

    pub fn import_local_folder(
        &self,
        folder_path: String,
        target_playlist_id: Option<String>,
    ) -> Result<u32, FfiError> {
        Ok(self
            .engine
            .import_local_folder(&folder_path, target_playlist_id.as_deref())?)
    }

    pub fn record_play(&self, track_json: String) -> Result<(), FfiError> {
        let track: MusicTrack = serde_json::from_str(&track_json)?;
        Ok(self.engine.record_play(&track)?)
    }

    pub fn play_history(&self, limit: u32) -> Result<String, FfiError> {
        Ok(serde_json::to_string(&self.engine.play_history(limit)?)?)
    }

    // ==================== Downloads ====================

    pub async fn start_download(
        &self,
        track_json: String,
        preferred_quality: Option<String>,
    ) -> Result<String, FfiError> {
        let track: MusicTrack = serde_json::from_str(&track_json)?;
        let q = preferred_quality.as_deref().and_then(Quality::from_str_opt);
        let task = self.engine.start_download(track, q).await?;
        Ok(serde_json::to_string(&task)?)
    }

    pub fn list_downloads(&self) -> Result<String, FfiError> {
        Ok(serde_json::to_string(&self.engine.list_downloads()?)?)
    }

    pub fn delete_download(&self, id: String) -> Result<(), FfiError> {
        Ok(self.engine.delete_download(&id)?)
    }

    // ==================== Dislike, Settings & Sync ====================

    pub fn add_dislike(
        &self,
        name: Option<String>,
        singer: Option<String>,
    ) -> Result<String, FfiError> {
        let rule = self.engine.add_dislike(name.as_deref(), singer.as_deref())?;
        Ok(serde_json::to_string(&rule)?)
    }

    pub fn list_dislikes(&self) -> Result<String, FfiError> {
        Ok(serde_json::to_string(&self.engine.list_dislikes()?)?)
    }

    pub fn delete_dislike(&self, id: i64) -> Result<(), FfiError> {
        Ok(self.engine.delete_dislike(id)?)
    }

    pub fn get_settings(&self) -> Result<String, FfiError> {
        Ok(serde_json::to_string(&self.engine.get_settings()?)?)
    }

    pub fn update_settings(&self, settings_json: String) -> Result<(), FfiError> {
        let settings: AppSettings = serde_json::from_str(&settings_json)?;
        Ok(self.engine.update_settings(&settings)?)
    }

    pub fn clear_caches(&self) -> Result<(), FfiError> {
        Ok(self.engine.clear_caches()?)
    }

    pub fn export_playlists_json(&self) -> Result<String, FfiError> {
        Ok(self.engine.export_playlists_json()?)
    }

    pub fn import_playlists_json(&self, json: String) -> Result<u32, FfiError> {
        Ok(self.engine.import_playlists_json(&json)?)
    }

    pub async fn run_sync(&self, mode: String) -> Result<String, FfiError> {
        Ok(self.engine.run_sync(&mode).await?)
    }

    pub async fn start_sync_server(&self, port: u16, auth_code: String) -> Result<String, FfiError> {
        Ok(self.engine.start_sync_server(port, auth_code).await?)
    }

    pub fn stop_sync_server(&self) -> Result<(), FfiError> {
        self.engine.stop_sync_server();
        Ok(())
    }

    pub fn sync_server_status(&self) -> Option<String> {
        self.engine.sync_server_status()
    }

    pub fn detect_legacy_lx_dir(&self) -> Option<String> {
        self.engine.detect_legacy_lx_dir()
    }

    pub async fn import_legacy_lx_data(
        &self,
        legacy_dir: Option<String>,
    ) -> Result<String, FfiError> {
        let report = self
            .engine
            .import_legacy_lx_data(legacy_dir.as_deref())
            .await?;
        Ok(serde_json::to_string(&report)?)
    }

    pub fn is_icloud_available(&self) -> bool {
        self.engine.is_icloud_available()
    }

    pub async fn backup_to_target(&self, target_json: String) -> Result<String, FfiError> {
        let target: lx_core::backup::CloudBackupTarget = serde_json::from_str(&target_json)?;
        Ok(self.engine.backup_to_target(&target).await?)
    }

    pub async fn restore_from_target(&self, target_json: String) -> Result<String, FfiError> {
        let target: lx_core::backup::CloudBackupTarget = serde_json::from_str(&target_json)?;
        let summary = self.engine.restore_from_target(&target).await?;
        Ok(serde_json::to_string(&summary)?)
    }
}
