#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod audio;

use audio::AudioBackend;
use lx_core::backup::CloudBackupTarget;
use lx_core::{LxMusicEngine, MusicSource, MusicTrack};
use slint::{ModelRc, SharedString, VecModel};
use std::rc::Rc;
use std::sync::{Arc, Mutex};

slint::include_modules!();

fn tracks_to_model(tracks: &[MusicTrack], engine: &LxMusicEngine) -> ModelRc<TrackItem> {
    let items: Vec<TrackItem> = tracks
        .iter()
        .map(|t| TrackItem {
            id: SharedString::from(&t.id),
            name: SharedString::from(&t.name),
            singer: SharedString::from(&t.singer),
            album: SharedString::from(&t.meta.album_name),
            source: SharedString::from(t.source.as_str().to_uppercase()),
            interval: SharedString::from(t.interval.as_deref().unwrap_or("--:--")),
            loved: engine.is_loved(&t.id).unwrap_or(false),
        })
        .collect();
    ModelRc::from(Rc::new(VecModel::from(items)))
}

fn main() {
    let rt = Arc::new(
        tokio::runtime::Builder::new_multi_thread()
            .enable_all()
            .build()
            .expect("tokio runtime"),
    );

    let data_dir = dirs::data_dir()
        .unwrap_or_else(|| std::path::PathBuf::from("."))
        .join("LXMusicMe");
    let engine = Arc::new(LxMusicEngine::new(&data_dir).expect("init LxMusicEngine"));
    let audio = Arc::new(AudioBackend::new());

    // Initialize saved custom user API on startup
    {
        let eng = engine.clone();
        rt.spawn(async move {
            let _ = eng.init_active_user_api().await;
        });
    }

    let ui = MainWindow::new().expect("create MainWindow");

    let search_cache: Arc<Mutex<Vec<MusicTrack>>> = Arc::new(Mutex::new(Vec::new()));
    let board_cache: Arc<Mutex<Vec<MusicTrack>>> = Arc::new(Mutex::new(Vec::new()));
    let playlist_cache: Arc<Mutex<Vec<MusicTrack>>> = Arc::new(Mutex::new(Vec::new()));
    let play_queue: Arc<Mutex<(Vec<MusicTrack>, usize)>> = Arc::new(Mutex::new((Vec::new(), 0)));

    // Populate initial playlists & user APIs
    let refresh_sidebar_data = {
        let eng = engine.clone();
        let ui_weak = ui.as_weak();
        let rt_c = rt.clone();
        let pl_cache = playlist_cache.clone();
        move || {
            let eng = eng.clone();
            let ui_weak = ui_weak.clone();
            let pl_cache = pl_cache.clone();
            rt_c.spawn(async move {
                let pls = eng.list_playlists().unwrap_or_default();
                let default_tracks = eng.get_playlist_tracks("default").unwrap_or_default();
                let apis = eng.list_user_apis().await.unwrap_or_default();
                *pl_cache.lock().unwrap() = default_tracks.clone();

                let _ = slint::invoke_from_event_loop(move || {
                    if let Some(w) = ui_weak.upgrade() {
                        let pl_items: Vec<PlaylistItem> = pls
                            .iter()
                            .map(|p| PlaylistItem {
                                id: SharedString::from(&p.id),
                                name: SharedString::from(&p.name),
                                count: p.track_count as i32,
                            })
                            .collect();
                        w.set_playlists(ModelRc::from(Rc::new(VecModel::from(pl_items))));
                        w.set_playlist_tracks(tracks_to_model(&default_tracks, &eng));

                        let api_items: Vec<UserApiItem> = apis
                            .iter()
                            .map(|a| UserApiItem {
                                id: SharedString::from(&a.id),
                                name: SharedString::from(&a.name),
                                version: SharedString::from(&a.version),
                                enabled: a.enabled,
                            })
                            .collect();
                        w.set_user_apis(ModelRc::from(Rc::new(VecModel::from(api_items))));
                    }
                });
            });
        }
    };
    refresh_sidebar_data();

    // Shared playback helper
    let start_track = {
        let eng = engine.clone();
        let aud = audio.clone();
        let rt_c = rt.clone();
        let ui_weak = ui.as_weak();
        move |track: MusicTrack| {
            let eng = eng.clone();
            let aud = aud.clone();
            let ui_weak = ui_weak.clone();
            let _ = slint::invoke_from_event_loop({
                let ui_w = ui_weak.clone();
                let name = track.name.clone();
                let singer = track.singer.clone();
                move || {
                    if let Some(w) = ui_w.upgrade() {
                        w.set_current_track_name(SharedString::from(name));
                        w.set_current_track_singer(SharedString::from(singer));
                        w.set_status_toast(SharedString::from("正在解析播放链接..."));
                    }
                }
            });

            rt_c.spawn(async move {
                match eng.resolve_audio_url(&track, None).await {
                    Ok(resolved) => {
                        let bytes_res = if let Some(path) = resolved.url.strip_prefix("file://") {
                            tokio::fs::read(path).await.map_err(|e| e.to_string())
                        } else {
                            eng.http
                                .get_bytes(&resolved.url, None)
                                .await
                                .map_err(|e| e.to_string())
                        };
                        match bytes_res {
                            Ok(bytes) => {
                                aud.play_bytes(bytes);
                                let _ = eng.record_play(&track);
                                let lyric_first = eng
                                    .get_lyric(&track)
                                    .await
                                    .ok()
                                    .and_then(|b| b.lines.first().map(|l| l.text.clone()))
                                    .unwrap_or_default();
                                let _ = slint::invoke_from_event_loop(move || {
                                    if let Some(w) = ui_weak.upgrade() {
                                        w.set_is_playing(true);
                                        w.set_current_lyric(SharedString::from(lyric_first));
                                        w.set_status_toast(SharedString::from(""));
                                    }
                                });
                            }
                            Err(e) => {
                                let _ = slint::invoke_from_event_loop(move || {
                                    if let Some(w) = ui_weak.upgrade() {
                                        w.set_status_toast(SharedString::from(format!("音频拉取失败: {e}")));
                                    }
                                });
                            }
                        }
                    }
                    Err(e) => {
                        let _ = slint::invoke_from_event_loop(move || {
                            if let Some(w) = ui_weak.upgrade() {
                                w.set_status_toast(SharedString::from(e.to_string()));
                            }
                        });
                    }
                }
            });
        }
    };

    // Search callback
    {
        let eng = engine.clone();
        let rt_c = rt.clone();
        let ui_weak = ui.as_weak();
        let cache = search_cache.clone();
        ui.on_do_search(move |src, kw| {
            let eng = eng.clone();
            let ui_weak = ui_weak.clone();
            let cache = cache.clone();
            let src_s = src.to_string();
            let kw_s = kw.to_string();
            if kw_s.trim().is_empty() {
                return;
            }
            if let Some(w) = ui_weak.upgrade() {
                w.set_is_searching(true);
            }
            rt_c.spawn(async move {
                let res = eng.search(&src_s, &kw_s, 1, 30).await;
                let _ = slint::invoke_from_event_loop(move || {
                    if let Some(w) = ui_weak.upgrade() {
                        w.set_is_searching(false);
                        match res {
                            Ok(sr) => {
                                *cache.lock().unwrap() = sr.tracks.clone();
                                w.set_search_tracks(tracks_to_model(&sr.tracks, &eng));
                            }
                            Err(e) => w.set_status_toast(SharedString::from(format!("搜索失败: {e}"))),
                        }
                    }
                });
            });
        });
    }

    // Leaderboard callback
    {
        let eng = engine.clone();
        let rt_c = rt.clone();
        let ui_weak = ui.as_weak();
        let cache = board_cache.clone();
        ui.on_load_board(move |src| {
            let eng = eng.clone();
            let ui_weak = ui_weak.clone();
            let cache = cache.clone();
            let msrc = MusicSource::from_str_opt(src.as_str()).unwrap_or(MusicSource::Wy);
            let bang_id = eng
                .leaderboard_boards(msrc)
                .first()
                .map(|b| b.bang_id.clone())
                .unwrap_or_else(|| "3778678".into());
            rt_c.spawn(async move {
                if let Ok(detail) = eng.leaderboard_detail(msrc, &bang_id, 1, 50).await {
                    let _ = slint::invoke_from_event_loop(move || {
                        if let Some(w) = ui_weak.upgrade() {
                            *cache.lock().unwrap() = detail.tracks.clone();
                            w.set_board_tracks(tracks_to_model(&detail.tracks, &eng));
                        }
                    });
                }
            });
        });
    }

    // Playlist select callback
    {
        let eng = engine.clone();
        let ui_weak = ui.as_weak();
        let cache = playlist_cache.clone();
        ui.on_select_playlist(move |pid| {
            if let Ok(tracks) = eng.get_playlist_tracks(pid.as_str()) {
                *cache.lock().unwrap() = tracks.clone();
                if let Some(w) = ui_weak.upgrade() {
                    w.set_playlist_tracks(tracks_to_model(&tracks, &eng));
                }
            }
        });
    }

    // Play callbacks
    {
        let cache = search_cache.clone();
        let q = play_queue.clone();
        let starter = start_track.clone();
        ui.on_play_search_track(move |idx| {
            let list = cache.lock().unwrap().clone();
            if let Some(t) = list.get(idx as usize).cloned() {
                *q.lock().unwrap() = (list, idx as usize);
                starter(t);
            }
        });
    }
    {
        let cache = board_cache.clone();
        let q = play_queue.clone();
        let starter = start_track.clone();
        ui.on_play_board_track(move |idx| {
            let list = cache.lock().unwrap().clone();
            if let Some(t) = list.get(idx as usize).cloned() {
                *q.lock().unwrap() = (list, idx as usize);
                starter(t);
            }
        });
    }
    {
        let cache = playlist_cache.clone();
        let q = play_queue.clone();
        let starter = start_track.clone();
        ui.on_play_playlist_track(move |idx| {
            let list = cache.lock().unwrap().clone();
            if let Some(t) = list.get(idx as usize).cloned() {
                *q.lock().unwrap() = (list, idx as usize);
                starter(t);
            }
        });
    }

    // Transport controls
    {
        let aud = audio.clone();
        let ui_weak = ui.as_weak();
        ui.on_toggle_play_pause(move || {
            aud.toggle_pause();
            if let Some(w) = ui_weak.upgrade() {
                w.set_is_playing(!w.get_is_playing());
            }
        });
    }
    {
        let q = play_queue.clone();
        let starter = start_track.clone();
        ui.on_play_next(move || {
            let mut guard = q.lock().unwrap();
            if !guard.0.is_empty() {
                guard.1 = (guard.1 + 1) % guard.0.len();
                let t = guard.0[guard.1].clone();
                drop(guard);
                starter(t);
            }
        });
    }
    {
        let q = play_queue.clone();
        let starter = start_track.clone();
        ui.on_play_prev(move || {
            let mut guard = q.lock().unwrap();
            if !guard.0.is_empty() {
                guard.1 = (guard.1 + guard.0.len() - 1) % guard.0.len();
                let t = guard.0[guard.1].clone();
                drop(guard);
                starter(t);
            }
        });
    }
    {
        let aud = audio.clone();
        ui.on_set_volume(move |v| aud.set_volume(v));
    }

    // Import User API .js
    {
        let eng = engine.clone();
        let rt_c = rt.clone();
        let ui_weak = ui.as_weak();
        let refresh = refresh_sidebar_data.clone();
        ui.on_import_user_api_file(move || {
            if let Some(path) = rfd::FileDialog::new()
                .add_filter("LX Music Script", &["js"])
                .pick_file()
            {
                if let Ok(script) = std::fs::read_to_string(&path) {
                    let eng = eng.clone();
                    let ui_weak = ui_weak.clone();
                    let refresh = refresh.clone();
                    rt_c.spawn(async move {
                        let msg = match eng.import_user_api_script(&script).await {
                            Ok(info) => format!("已导入并启用音源「{}」", info.name),
                            Err(e) => format!("导入失败: {e}"),
                        };
                        refresh();
                        let _ = slint::invoke_from_event_loop(move || {
                            if let Some(w) = ui_weak.upgrade() {
                                w.set_status_toast(SharedString::from(msg));
                            }
                        });
                    });
                }
            }
        });
    }

    // Activate User API
    {
        let eng = engine.clone();
        let rt_c = rt.clone();
        let ui_weak = ui.as_weak();
        let refresh = refresh_sidebar_data.clone();
        ui.on_activate_user_api(move |id| {
            let eng = eng.clone();
            let ui_weak = ui_weak.clone();
            let refresh = refresh.clone();
            let id_s = id.to_string();
            rt_c.spawn(async move {
                let msg = match eng.activate_user_api(&id_s).await {
                    Ok(info) => format!("已切换音源「{}」", info.name),
                    Err(e) => format!("启用失败: {e}"),
                };
                refresh();
                let _ = slint::invoke_from_event_loop(move || {
                    if let Some(w) = ui_weak.upgrade() {
                        w.set_status_toast(SharedString::from(msg));
                    }
                });
            });
        });
    }

    // Local & WebDAV Backup / Restore
    {
        let eng = engine.clone();
        let rt_c = rt.clone();
        let ui_weak = ui.as_weak();
        ui.on_backup_local(move || {
            if let Some(path) = rfd::FileDialog::new()
                .set_file_name("lx-music-me-backup.json")
                .add_filter("JSON", &["json"])
                .save_file()
            {
                let eng = eng.clone();
                let ui_weak = ui_weak.clone();
                let target = CloudBackupTarget::Local {
                    file_path: path.to_string_lossy().to_string(),
                };
                rt_c.spawn(async move {
                    let msg = eng
                        .backup_to_target(&target)
                        .await
                        .unwrap_or_else(|e| format!("备份失败: {e}"));
                    let _ = slint::invoke_from_event_loop(move || {
                        if let Some(w) = ui_weak.upgrade() {
                            w.set_status_toast(SharedString::from(msg));
                        }
                    });
                });
            }
        });
    }
    {
        let eng = engine.clone();
        let rt_c = rt.clone();
        let ui_weak = ui.as_weak();
        let refresh = refresh_sidebar_data.clone();
        ui.on_restore_local(move || {
            if let Some(path) = rfd::FileDialog::new()
                .add_filter("JSON", &["json"])
                .pick_file()
            {
                let eng = eng.clone();
                let ui_weak = ui_weak.clone();
                let refresh = refresh.clone();
                let target = CloudBackupTarget::Local {
                    file_path: path.to_string_lossy().to_string(),
                };
                rt_c.spawn(async move {
                    let msg = match eng.restore_from_target(&target).await {
                        Ok(s) => format!("恢复成功：{} 歌单，{} 首歌", s.playlists_restored, s.tracks_restored),
                        Err(e) => format!("恢复失败: {e}"),
                    };
                    refresh();
                    let _ = slint::invoke_from_event_loop(move || {
                        if let Some(w) = ui_weak.upgrade() {
                            w.set_status_toast(SharedString::from(msg));
                        }
                    });
                });
            }
        });
    }
    {
        let eng = engine.clone();
        let rt_c = rt.clone();
        let ui_weak = ui.as_weak();
        ui.on_backup_webdav(move |url, user, pass| {
            let eng = eng.clone();
            let ui_weak = ui_weak.clone();
            let target = CloudBackupTarget::WebDav {
                url: url.to_string(),
                username: user.to_string(),
                password: pass.to_string(),
            };
            rt_c.spawn(async move {
                let msg = eng
                    .backup_to_target(&target)
                    .await
                    .unwrap_or_else(|e| format!("WebDAV 备份失败: {e}"));
                let _ = slint::invoke_from_event_loop(move || {
                    if let Some(w) = ui_weak.upgrade() {
                        w.set_status_toast(SharedString::from(msg));
                    }
                });
            });
        });
    }
    {
        let eng = engine.clone();
        let rt_c = rt.clone();
        let ui_weak = ui.as_weak();
        let refresh = refresh_sidebar_data.clone();
        ui.on_restore_webdav(move |url, user, pass| {
            let eng = eng.clone();
            let ui_weak = ui_weak.clone();
            let refresh = refresh.clone();
            let target = CloudBackupTarget::WebDav {
                url: url.to_string(),
                username: user.to_string(),
                password: pass.to_string(),
            };
            rt_c.spawn(async move {
                let msg = match eng.restore_from_target(&target).await {
                    Ok(s) => format!("WebDAV 恢复成功：{} 歌单，{} 首歌", s.playlists_restored, s.tracks_restored),
                    Err(e) => format!("WebDAV 恢复失败: {e}"),
                };
                refresh();
                let _ = slint::invoke_from_event_loop(move || {
                    if let Some(w) = ui_weak.upgrade() {
                        w.set_status_toast(SharedString::from(msg));
                    }
                });
            });
        });
    }

    ui.run().expect("run MainWindow");
}
