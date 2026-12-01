use crate::crypto::md5_hex;
use crate::error::LxResult;
use crate::models::{format_play_time, MusicMeta, MusicSource, MusicTrack};
use lofty::prelude::{Accessor, AudioFile, TaggedFileExt};
use lofty::probe::Probe;
use std::path::Path;
use walkdir::WalkDir;

const SUPPORTED_EXTS: &[&str] = &["mp3", "flac", "m4a", "aac", "wav", "ogg", "alac", "aiff"];

pub fn scan_local_directory(dir: &Path) -> LxResult<Vec<MusicTrack>> {
    let mut tracks = Vec::new();
    for entry in WalkDir::new(dir).follow_links(true).into_iter().flatten() {
        if !entry.file_type().is_file() {
            continue;
        }
        let path = entry.path();
        let ext = path
            .extension()
            .and_then(|e| e.to_str())
            .map(|s| s.to_lowercase())
            .unwrap_or_default();
        if !SUPPORTED_EXTS.contains(&ext.as_str()) {
            continue;
        }

        let path_str = path.to_string_lossy().to_string();
        let id = format!("local_{}", &md5_hex(path_str.as_bytes())[..16]);

        let fallback_name = path
            .file_stem()
            .and_then(|s| s.to_str())
            .unwrap_or("Unknown")
            .to_string();

        let (mut name, mut singer, mut album, mut duration_secs) =
            (fallback_name, "本地歌手".to_string(), "本地音乐".to_string(), None);

        if let Ok(probe) = Probe::open(path) {
            if let Ok(tagged) = probe.read() {
                let dur = tagged.properties().duration().as_secs() as u32;
                if dur > 0 {
                    duration_secs = Some(dur);
                }
                if let Some(tag) = tagged.primary_tag().or_else(|| tagged.first_tag()) {
                    if let Some(t) = tag.title() {
                        if !t.trim().is_empty() {
                            name = t.to_string();
                        }
                    }
                    if let Some(a) = tag.artist() {
                        if !a.trim().is_empty() {
                            singer = a.to_string();
                        }
                    }
                    if let Some(al) = tag.album() {
                        if !al.trim().is_empty() {
                            album = al.to_string();
                        }
                    }
                }
            }
        }

        tracks.push(MusicTrack {
            id,
            name,
            singer,
            source: MusicSource::Local,
            interval: duration_secs.map(format_play_time),
            duration_secs,
            meta: MusicMeta {
                song_id: path_str.clone(),
                album_name: album,
                file_path: Some(path_str),
                ext: Some(ext),
                ..Default::default()
            },
        });
    }
    Ok(tracks)
}
