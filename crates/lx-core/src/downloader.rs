use crate::db::Database;
use crate::error::{LxError, LxResult};
use crate::http::HttpClient;
use crate::models::{AppSettings, DownloadStatus, DownloadTask, LyricBundle, MusicTrack, Quality};
use chrono::Utc;
use futures::StreamExt;
use lofty::config::WriteOptions;
use lofty::picture::{MimeType, Picture, PictureType};
use lofty::prelude::{Accessor, AudioFile, TaggedFileExt};
use lofty::probe::Probe;
use lofty::tag::{ItemKey, ItemValue, Tag, TagItem};
use std::path::{Path, PathBuf};
use std::sync::Arc;
use tokio::io::AsyncWriteExt;
use tokio::sync::Semaphore;

pub struct DownloadManager {
    db: Arc<Database>,
    http: Arc<HttpClient>,
    semaphore: Arc<Semaphore>,
}

impl DownloadManager {
    pub fn new(db: Arc<Database>, http: Arc<HttpClient>, max_concurrent: usize) -> Self {
        Self {
            db,
            http,
            semaphore: Arc::new(Semaphore::new(max_concurrent.max(1))),
        }
    }

    pub fn build_target_path(
        track: &MusicTrack,
        quality: &Quality,
        settings: &AppSettings,
    ) -> PathBuf {
        let dir = if settings.download_dir.trim().is_empty() {
            std::env::var("HOME")
                .map(|h| PathBuf::from(h).join("Music").join("LXMusicMe"))
                .unwrap_or_else(|_| PathBuf::from("/tmp/LXMusicMe"))
        } else {
            PathBuf::from(&settings.download_dir)
        };

        let sanitize = |s: &str| -> String {
            s.chars()
                .map(|c| match c {
                    '/' | '\\' | ':' | '*' | '?' | '"' | '<' | '>' | '|' => '_',
                    _ => c,
                })
                .collect::<String>()
                .trim()
                .to_string()
        };

        let template = if settings.file_name_template.trim().is_empty() {
            "{singer} - {name}"
        } else {
            &settings.file_name_template
        };

        let base_name = template
            .replace("{name}", &sanitize(&track.name))
            .replace("{singer}", &sanitize(&track.singer))
            .replace("{album}", &sanitize(&track.meta.album_name));

        let ext = quality.ext();
        dir.join(format!("{base_name}.{ext}"))
    }

    pub async fn download_track(
        &self,
        track: MusicTrack,
        url: String,
        quality: Quality,
        lyric: Option<LyricBundle>,
        settings: AppSettings,
    ) -> LxResult<DownloadTask> {
        let target_path = Self::build_target_path(&track, &quality, &settings);
        if let Some(parent) = target_path.parent() {
            tokio::fs::create_dir_all(parent).await?;
        }

        let mut task = DownloadTask {
            id: format!("dl_{}_{}", track.id, quality.as_str()),
            track: track.clone(),
            quality: quality.clone(),
            status: DownloadStatus::Pending,
            status_text: "等待下载".into(),
            downloaded_bytes: 0,
            total_bytes: 0,
            file_path: target_path.to_string_lossy().to_string(),
            created_at: Utc::now().timestamp(),
        };
        self.db.upsert_download_task(&task)?;

        let _permit = self
            .semaphore
            .acquire()
            .await
            .map_err(|_| LxError::Io("Download semaphore closed".into()))?;

        task.status = DownloadStatus::Downloading;
        task.status_text = "下载中".into();
        self.db.upsert_download_task(&task)?;

        let client = self.http.inner();
        let resp = match client.get(&url).send().await {
            Ok(r) if r.status().is_success() => r,
            Ok(r) => {
                task.status = DownloadStatus::Failed;
                task.status_text = format!("HTTP {}", r.status().as_u16());
                self.db.upsert_download_task(&task)?;
                return Err(LxError::Network(task.status_text.clone()));
            }
            Err(e) => {
                task.status = DownloadStatus::Failed;
                task.status_text = format!("网络错误: {e}");
                self.db.upsert_download_task(&task)?;
                return Err(LxError::Network(e.to_string()));
            }
        };

        task.total_bytes = resp.content_length().unwrap_or(0);
        let mut file = tokio::fs::File::create(&target_path).await?;
        let mut stream = resp.bytes_stream();
        let mut last_saved = 0u64;

        while let Some(chunk_res) = stream.next().await {
            match chunk_res {
                Ok(chunk) => {
                    file.write_all(&chunk).await?;
                    task.downloaded_bytes += chunk.len() as u64;
                    if task.downloaded_bytes - last_saved >= 256 * 1024 {
                        last_saved = task.downloaded_bytes;
                        let _ = self.db.upsert_download_task(&task);
                    }
                }
                Err(e) => {
                    task.status = DownloadStatus::Failed;
                    task.status_text = format!("写入中断: {e}");
                    self.db.upsert_download_task(&task)?;
                    return Err(LxError::Network(e.to_string()));
                }
            }
        }
        file.flush().await?;
        drop(file);

        // Write audio metadata tags (title, artist, album, cover, embedded lyrics)
        if settings.write_metadata_tags {
            let cover_bytes = if let Some(ref pic_url) = track.meta.pic_url {
                self.http.get_bytes(pic_url, None).await.ok()
            } else {
                None
            };
            let embed_lrc = if settings.embed_lyric_in_file {
                lyric.as_ref().map(|b| b.raw_lyric.clone())
            } else {
                None
            };
            let path_clone = target_path.clone();
            let track_clone = track.clone();
            let _ = tokio::task::spawn_blocking(move || {
                write_audio_tags(&path_clone, &track_clone, cover_bytes.as_deref(), embed_lrc.as_deref())
            })
            .await;
        }

        task.status = DownloadStatus::Completed;
        task.status_text = "下载完成".into();
        if task.total_bytes == 0 {
            task.total_bytes = task.downloaded_bytes;
        }
        self.db.upsert_download_task(&task)?;
        Ok(task)
    }
}

fn write_audio_tags(
    path: &Path,
    track: &MusicTrack,
    cover_bytes: Option<&[u8]>,
    raw_lyric: Option<&str>,
) -> LxResult<()> {
    let mut tagged_file = Probe::open(path)
        .map_err(|e| LxError::Io(format!("lofty open: {e}")))?
        .read()
        .map_err(|e| LxError::Io(format!("lofty read: {e}")))?;

    let tag_type = tagged_file.primary_tag_type();
    if tagged_file.primary_tag().is_none() {
        tagged_file.insert_tag(Tag::new(tag_type));
    }

    if let Some(tag) = tagged_file.primary_tag_mut() {
        tag.set_title(track.name.clone());
        tag.set_artist(track.singer.clone());
        if !track.meta.album_name.is_empty() {
            tag.set_album(track.meta.album_name.clone());
        }
        if let Some(lrc) = raw_lyric.filter(|s| !s.trim().is_empty()) {
            tag.insert(TagItem::new(
                ItemKey::Lyrics,
                ItemValue::Text(lrc.to_string()),
            ));
        }
        if let Some(bytes) = cover_bytes.filter(|b| b.len() > 16) {
            let mime = if bytes.starts_with(&[0x89, 0x50, 0x4E, 0x47]) {
                MimeType::Png
            } else {
                MimeType::Jpeg
            };
            let pic = Picture::new_unchecked(
                PictureType::CoverFront,
                Some(mime),
                None,
                bytes.to_vec(),
            );
            tag.push_picture(pic);
        }
    }

    tagged_file
        .save_to_path(path, WriteOptions::default())
        .map_err(|e| LxError::Io(format!("lofty save: {e}")))?;
    Ok(())
}
