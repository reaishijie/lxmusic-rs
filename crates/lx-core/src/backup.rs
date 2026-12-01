use crate::db::{Database, DEFAULT_PLAYLIST_ID, LOVE_PLAYLIST_ID};
use crate::error::{LxError, LxResult};
use crate::http::HttpClient;
use crate::models::{AppSettings, DislikeRule, MusicSource, MusicTrack};
use base64::Engine;
use chrono::Utc;
use hmac::{Hmac, Mac};
use reqwest::header::{AUTHORIZATION, CONTENT_TYPE};
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::path::{Path, PathBuf};

type HmacSha256 = Hmac<Sha256>;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BackupUserApi {
    pub id: String,
    pub name: String,
    pub description: String,
    pub author: String,
    pub homepage: String,
    pub version: String,
    pub script: String,
    pub enabled: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BackupPlaylist {
    pub id: String,
    pub name: String,
    pub is_system: bool,
    pub source: Option<MusicSource>,
    pub source_list_id: Option<String>,
    pub tracks: Vec<MusicTrack>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct FullBackupSnapshot {
    pub format_version: u32,
    pub app: String,
    pub exported_at: i64,
    pub settings: AppSettings,
    pub playlists: Vec<BackupPlaylist>,
    pub user_apis: Vec<BackupUserApi>,
    pub dislike_rules: Vec<DislikeRule>,
    pub search_history: Vec<String>,
    pub play_history: Vec<MusicTrack>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct BackupRestoreSummary {
    pub playlists_restored: u32,
    pub tracks_restored: u32,
    pub user_apis_restored: u32,
    pub dislikes_restored: u32,
    pub settings_restored: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(tag = "provider", rename_all = "snake_case")]
pub enum CloudBackupTarget {
    Local {
        file_path: String,
    },
    ICloud {
        /// Relative file name inside iCloud Drive/LXMusicMe/
        file_name: Option<String>,
    },
    WebDav {
        /// Full WebDAV folder or file URL, e.g. https://dav.jianguoyun.com/dav/LXMusicMe/backup.json
        url: String,
        username: String,
        password: String,
    },
    S3 {
        /// e.g. https://s3.us-east-1.amazonaws.com or https://<account>.r2.cloudflarestorage.com
        endpoint: String,
        region: String,
        bucket: String,
        object_key: String,
        access_key: String,
        secret_key: String,
        path_style: bool,
    },
    GoogleDrive {
        /// OAuth2 Bearer access token (or refreshed via client_id/client_secret/refresh_token)
        access_token: String,
        file_name: Option<String>,
    },
    OneDrive {
        /// Microsoft Graph OAuth2 Bearer access token
        access_token: String,
        file_name: Option<String>,
    },
}

/// Build a complete snapshot of all settings, playlists, user APIs, dislikes, and histories.
pub fn create_full_snapshot(db: &Database) -> LxResult<FullBackupSnapshot> {
    let settings = db.load_settings()?;
    let raw_playlists = db.list_playlists()?;
    let mut playlists = Vec::with_capacity(raw_playlists.len());
    for pl in raw_playlists {
        let tracks = db.get_playlist_tracks(&pl.id)?;
        playlists.push(BackupPlaylist {
            id: pl.id,
            name: pl.name,
            is_system: pl.is_system,
            source: pl.source,
            source_list_id: pl.source_list_id,
            tracks,
        });
    }

    let api_infos = db.list_user_apis()?;
    let mut user_apis = Vec::with_capacity(api_infos.len());
    for info in api_infos {
        if let Some((_, script)) = db.get_user_api_script(&info.id)? {
            user_apis.push(BackupUserApi {
                id: info.id,
                name: info.name,
                description: info.description,
                author: info.author,
                homepage: info.homepage,
                version: info.version,
                script,
                enabled: info.enabled,
            });
        }
    }

    let dislike_rules = db.list_dislike_rules()?;
    let search_history = db.list_search_history(100)?;
    let play_history = db.list_play_history(200)?;

    Ok(FullBackupSnapshot {
        format_version: 2,
        app: "LXMusicMe".into(),
        exported_at: Utc::now().timestamp(),
        settings,
        playlists,
        user_apis,
        dislike_rules,
        search_history,
        play_history,
    })
}

/// Restore a full backup snapshot into the database.
pub fn restore_full_snapshot(db: &Database, json_str: &str) -> LxResult<BackupRestoreSummary> {
    let snap: FullBackupSnapshot = serde_json::from_str(json_str)
        .map_err(|e| LxError::InvalidInput(format!("无效的备份文件格式: {e}")))?;

    let mut summary = BackupRestoreSummary {
        playlists_restored: 0,
        tracks_restored: 0,
        user_apis_restored: 0,
        dislikes_restored: 0,
        settings_restored: false,
    };

    // 1. Settings
    db.save_settings(&snap.settings)?;
    summary.settings_restored = true;

    // 2. Playlists & tracks
    let existing = db.list_playlists()?;
    for pl in snap.playlists {
        let target_id = if pl.id == DEFAULT_PLAYLIST_ID || pl.id == LOVE_PLAYLIST_ID {
            pl.id.clone()
        } else if let Some(found) = existing.iter().find(|e| e.name == pl.name && !e.is_system) {
            found.id.clone()
        } else {
            db.create_playlist(&pl.name, pl.source, pl.source_list_id.as_deref())?
                .id
        };
        let count = pl.tracks.len() as u32;
        db.add_tracks_to_playlist(&target_id, &pl.tracks, false)?;
        summary.playlists_restored += 1;
        summary.tracks_restored += count;
    }

    // 3. Custom User APIs
    let mut active_id: Option<String> = None;
    for api in snap.user_apis {
        db.save_user_api(
            &api.id,
            &api.name,
            &api.description,
            &api.author,
            &api.homepage,
            &api.version,
            &api.script,
        )?;
        if api.enabled {
            active_id = Some(api.id);
        }
        summary.user_apis_restored += 1;
    }
    if active_id.is_some() {
        db.set_active_user_api(active_id.as_deref())?;
    }

    // 4. Dislike rules
    let existing_dislikes = db.list_dislike_rules()?;
    for rule in snap.dislike_rules {
        let dup = existing_dislikes
            .iter()
            .any(|r| r.name == rule.name && r.singer == rule.singer);
        if !dup {
            db.add_dislike_rule(rule.name.as_deref(), rule.singer.as_deref())?;
            summary.dislikes_restored += 1;
        }
    }

    // 5. Search & play history
    for kw in snap.search_history.iter().rev() {
        let _ = db.add_search_history(kw);
    }
    for track in snap.play_history.iter().rev() {
        let _ = db.record_play_history(track);
    }

    Ok(summary)
}

/// Detect iCloud Drive directory on macOS.
pub fn icloud_backup_path(file_name: Option<&str>) -> LxResult<PathBuf> {
    let home = std::env::var("HOME")
        .map_err(|_| LxError::Io("Cannot determine HOME directory".into()))?;
    let icloud_root = PathBuf::from(home)
        .join("Library")
        .join("Mobile Documents")
        .join("com~apple~CloudDocs");
    if !icloud_root.exists() {
        return Err(LxError::NotFound(
            "未检测到 iCloud Drive 目录，请确认已在系统设置中开启 iCloud 云盘".into(),
        ));
    }
    let name = file_name
        .filter(|s| !s.trim().is_empty())
        .unwrap_or("lx-music-me-backup.json");
    Ok(icloud_root.join("LXMusicMe").join(name))
}

pub async fn push_backup(
    http: &HttpClient,
    target: &CloudBackupTarget,
    json_payload: &str,
) -> LxResult<String> {
    match target {
        CloudBackupTarget::Local { file_path } => {
            let path = Path::new(file_path);
            if let Some(parent) = path.parent() {
                tokio::fs::create_dir_all(parent).await?;
            }
            tokio::fs::write(path, json_payload.as_bytes()).await?;
            Ok(format!("已备份到本地: {file_path}"))
        }
        CloudBackupTarget::ICloud { file_name } => {
            let path = icloud_backup_path(file_name.as_deref())?;
            if let Some(parent) = path.parent() {
                tokio::fs::create_dir_all(parent).await?;
            }
            tokio::fs::write(&path, json_payload.as_bytes()).await?;
            Ok(format!("已备份到 iCloud Drive: {}", path.display()))
        }
        CloudBackupTarget::WebDav {
            url,
            username,
            password,
        } => {
            let client = http.inner();
            let auth = basic_auth_header(username, password);
            // Best-effort MKCOL on parent directory
            if let Some(slash) = url.rfind('/') {
                let parent_url = &url[..=slash];
                if let Ok(mkcol) = reqwest::Method::from_bytes(b"MKCOL") {
                    let _ = client
                        .request(mkcol, parent_url)
                        .header(AUTHORIZATION, &auth)
                        .send()
                        .await;
                }
            }
            let resp = client
                .put(url)
                .header(AUTHORIZATION, auth)
                .header(CONTENT_TYPE, "application/json; charset=utf-8")
                .body(json_payload.to_string())
                .send()
                .await?;
            if !resp.status().is_success() {
                return Err(LxError::Network(format!(
                    "WebDAV 上传失败: HTTP {}",
                    resp.status().as_u16()
                )));
            }
            Ok("已成功备份到 WebDAV".into())
        }
        CloudBackupTarget::S3 {
            endpoint,
            region,
            bucket,
            object_key,
            access_key,
            secret_key,
            path_style,
        } => {
            s3_put_object(
                http,
                endpoint,
                region,
                bucket,
                object_key,
                access_key,
                secret_key,
                *path_style,
                json_payload.as_bytes(),
            )
            .await?;
            Ok(format!("已成功备份到 S3 ({bucket}/{object_key})"))
        }
        CloudBackupTarget::GoogleDrive {
            access_token,
            file_name,
        } => {
            let name = file_name
                .as_deref()
                .filter(|s| !s.trim().is_empty())
                .unwrap_or("lx-music-me-backup.json");
            gdrive_upload(http, access_token, name, json_payload).await?;
            Ok(format!("已成功备份到 Google Drive ({name})"))
        }
        CloudBackupTarget::OneDrive {
            access_token,
            file_name,
        } => {
            let name = file_name
                .as_deref()
                .filter(|s| !s.trim().is_empty())
                .unwrap_or("lx-music-me-backup.json");
            onedrive_upload(http, access_token, name, json_payload).await?;
            Ok(format!("已成功备份到 OneDrive ({name})"))
        }
    }
}

pub async fn pull_backup(http: &HttpClient, target: &CloudBackupTarget) -> LxResult<String> {
    match target {
        CloudBackupTarget::Local { file_path } => {
            let bytes = tokio::fs::read(file_path).await?;
            Ok(String::from_utf8_lossy(&bytes).to_string())
        }
        CloudBackupTarget::ICloud { file_name } => {
            let path = icloud_backup_path(file_name.as_deref())?;
            let bytes = tokio::fs::read(&path).await?;
            Ok(String::from_utf8_lossy(&bytes).to_string())
        }
        CloudBackupTarget::WebDav {
            url,
            username,
            password,
        } => {
            let client = http.inner();
            let resp = client
                .get(url)
                .header(AUTHORIZATION, basic_auth_header(username, password))
                .send()
                .await?;
            if !resp.status().is_success() {
                return Err(LxError::Network(format!(
                    "WebDAV 下载失败: HTTP {}",
                    resp.status().as_u16()
                )));
            }
            Ok(resp.text().await?)
        }
        CloudBackupTarget::S3 {
            endpoint,
            region,
            bucket,
            object_key,
            access_key,
            secret_key,
            path_style,
        } => {
            s3_get_object(
                http,
                endpoint,
                region,
                bucket,
                object_key,
                access_key,
                secret_key,
                *path_style,
            )
            .await
        }
        CloudBackupTarget::GoogleDrive {
            access_token,
            file_name,
        } => {
            let name = file_name
                .as_deref()
                .filter(|s| !s.trim().is_empty())
                .unwrap_or("lx-music-me-backup.json");
            gdrive_download(http, access_token, name).await
        }
        CloudBackupTarget::OneDrive {
            access_token,
            file_name,
        } => {
            let name = file_name
                .as_deref()
                .filter(|s| !s.trim().is_empty())
                .unwrap_or("lx-music-me-backup.json");
            onedrive_download(http, access_token, name).await
        }
    }
}

fn basic_auth_header(user: &str, pass: &str) -> String {
    let encoded = base64::engine::general_purpose::STANDARD.encode(format!("{user}:{pass}"));
    format!("Basic {encoded}")
}

// ==================== AWS S3 Signature V4 ====================

fn sha256_hex(data: &[u8]) -> String {
    let mut h = Sha256::new();
    h.update(data);
    hex::encode(h.finalize())
}

fn hmac_sha256(key: &[u8], data: &[u8]) -> Vec<u8> {
    let mut mac = HmacSha256::new_from_slice(key).expect("HMAC accepts any key size");
    mac.update(data);
    mac.finalize().into_bytes().to_vec()
}

pub fn build_s3_sigv4_headers(
    method: &str,
    endpoint: &str,
    region: &str,
    bucket: &str,
    object_key: &str,
    access_key: &str,
    secret_key: &str,
    path_style: bool,
    payload: &[u8],
) -> LxResult<(String, String, String, String)> {
    let parsed = url::Url::parse(endpoint)
        .map_err(|e| LxError::InvalidInput(format!("无效的 S3 Endpoint: {e}")))?;
    let scheme = parsed.scheme();
    let base_host = parsed
        .host_str()
        .ok_or_else(|| LxError::InvalidInput("S3 Endpoint 缺少主机名".into()))?;
    let port_suffix = parsed.port().map(|p| format!(":{p}")).unwrap_or_default();
    let key_clean = object_key.trim_start_matches('/');

    let (host, canonical_uri) = if path_style {
        (
            format!("{base_host}{port_suffix}"),
            format!("/{bucket}/{key_clean}"),
        )
    } else {
        (
            format!("{bucket}.{base_host}{port_suffix}"),
            format!("/{key_clean}"),
        )
    };

    let full_url = format!("{scheme}://{host}{canonical_uri}");
    let now = Utc::now();
    let amz_date = now.format("%Y%m%dT%H%M%SZ").to_string();
    let date_stamp = now.format("%Y%m%d").to_string();
    let payload_hash = sha256_hex(payload);

    let canonical_headers = format!(
        "host:{host}\nx-amz-content-sha256:{payload_hash}\nx-amz-date:{amz_date}\n"
    );
    let signed_headers = "host;x-amz-content-sha256;x-amz-date";
    let canonical_request = format!(
        "{method}\n{canonical_uri}\n\n{canonical_headers}\n{signed_headers}\n{payload_hash}"
    );

    let credential_scope = format!("{date_stamp}/{region}/s3/aws4_request");
    let string_to_sign = format!(
        "AWS4-HMAC-SHA256\n{amz_date}\n{credential_scope}\n{}",
        sha256_hex(canonical_request.as_bytes())
    );

    let k_date = hmac_sha256(format!("AWS4{secret_key}").as_bytes(), date_stamp.as_bytes());
    let k_region = hmac_sha256(&k_date, region.as_bytes());
    let k_service = hmac_sha256(&k_region, b"s3");
    let k_signing = hmac_sha256(&k_service, b"aws4_request");
    let signature = hex::encode(hmac_sha256(&k_signing, string_to_sign.as_bytes()));

    let authorization = format!(
        "AWS4-HMAC-SHA256 Credential={access_key}/{credential_scope}, SignedHeaders={signed_headers}, Signature={signature}"
    );

    Ok((full_url, amz_date, payload_hash, authorization))
}

#[allow(clippy::too_many_arguments)]
async fn s3_put_object(
    http: &HttpClient,
    endpoint: &str,
    region: &str,
    bucket: &str,
    object_key: &str,
    access_key: &str,
    secret_key: &str,
    path_style: bool,
    payload: &[u8],
) -> LxResult<()> {
    let (url, amz_date, payload_hash, auth) = build_s3_sigv4_headers(
        "PUT",
        endpoint,
        region,
        bucket,
        object_key,
        access_key,
        secret_key,
        path_style,
        payload,
    )?;
    let resp = http
        .inner()
        .put(&url)
        .header("x-amz-date", amz_date)
        .header("x-amz-content-sha256", payload_hash)
        .header(AUTHORIZATION, auth)
        .header(CONTENT_TYPE, "application/json")
        .body(payload.to_vec())
        .send()
        .await?;
    if !resp.status().is_success() {
        let code = resp.status().as_u16();
        let err_txt = resp.text().await.unwrap_or_default();
        return Err(LxError::Network(format!("S3 PUT 失败 (HTTP {code}): {err_txt}")));
    }
    Ok(())
}

#[allow(clippy::too_many_arguments)]
async fn s3_get_object(
    http: &HttpClient,
    endpoint: &str,
    region: &str,
    bucket: &str,
    object_key: &str,
    access_key: &str,
    secret_key: &str,
    path_style: bool,
) -> LxResult<String> {
    let (url, amz_date, payload_hash, auth) = build_s3_sigv4_headers(
        "GET",
        endpoint,
        region,
        bucket,
        object_key,
        access_key,
        secret_key,
        path_style,
        b"",
    )?;
    let resp = http
        .inner()
        .get(&url)
        .header("x-amz-date", amz_date)
        .header("x-amz-content-sha256", payload_hash)
        .header(AUTHORIZATION, auth)
        .send()
        .await?;
    if !resp.status().is_success() {
        return Err(LxError::Network(format!(
            "S3 GET 失败: HTTP {}",
            resp.status().as_u16()
        )));
    }
    Ok(resp.text().await?)
}

// ==================== Google Drive REST API v3 ====================

async fn gdrive_find_file_id(
    http: &HttpClient,
    access_token: &str,
    file_name: &str,
) -> LxResult<Option<String>> {
    let query = format!("name='{file_name}' and trashed=false");
    let q = urlencoding::encode(&query);
    let url = format!("https://www.googleapis.com/drive/v3/files?q={q}&fields=files(id,name)");
    let resp = http
        .inner()
        .get(&url)
        .bearer_auth(access_token)
        .send()
        .await?;
    if !resp.status().is_success() {
        return Err(LxError::Network(format!(
            "Google Drive 查询失败: HTTP {}",
            resp.status().as_u16()
        )));
    }
    let val: serde_json::Value = resp.json().await?;
    Ok(val
        .pointer("/files/0/id")
        .and_then(|v| v.as_str())
        .map(|s| s.to_string()))
}

async fn gdrive_upload(
    http: &HttpClient,
    access_token: &str,
    file_name: &str,
    json_payload: &str,
) -> LxResult<()> {
    let existing = gdrive_find_file_id(http, access_token, file_name).await?;
    let client = http.inner();
    if let Some(file_id) = existing {
        let url = format!(
            "https://www.googleapis.com/upload/drive/v3/files/{file_id}?uploadType=media"
        );
        let resp = client
            .patch(&url)
            .bearer_auth(access_token)
            .header(CONTENT_TYPE, "application/json")
            .body(json_payload.to_string())
            .send()
            .await?;
        if !resp.status().is_success() {
            return Err(LxError::Network(format!(
                "Google Drive 更新失败: HTTP {}",
                resp.status().as_u16()
            )));
        }
    } else {
        let boundary = "lx_music_me_boundary_987654";
        let metadata = serde_json::json!({
            "name": file_name,
            "mimeType": "application/json"
        })
        .to_string();
        let body = format!(
            "--{boundary}\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n{metadata}\r\n--{boundary}\r\nContent-Type: application/json\r\n\r\n{json_payload}\r\n--{boundary}--"
        );
        let resp = client
            .post("https://www.googleapis.com/upload/drive/v3/files?uploadType=multipart")
            .bearer_auth(access_token)
            .header(CONTENT_TYPE, format!("multipart/related; boundary={boundary}"))
            .body(body)
            .send()
            .await?;
        if !resp.status().is_success() {
            return Err(LxError::Network(format!(
                "Google Drive 创建失败: HTTP {}",
                resp.status().as_u16()
            )));
        }
    }
    Ok(())
}

async fn gdrive_download(
    http: &HttpClient,
    access_token: &str,
    file_name: &str,
) -> LxResult<String> {
    let file_id = gdrive_find_file_id(http, access_token, file_name)
        .await?
        .ok_or_else(|| LxError::NotFound(format!("Google Drive 中未找到备份文件 {file_name}")))?;
    let url = format!("https://www.googleapis.com/drive/v3/files/{file_id}?alt=media");
    let resp = http
        .inner()
        .get(&url)
        .bearer_auth(access_token)
        .send()
        .await?;
    if !resp.status().is_success() {
        return Err(LxError::Network(format!(
            "Google Drive 下载失败: HTTP {}",
            resp.status().as_u16()
        )));
    }
    Ok(resp.text().await?)
}

// ==================== Microsoft OneDrive (Graph API) ====================

async fn onedrive_upload(
    http: &HttpClient,
    access_token: &str,
    file_name: &str,
    json_payload: &str,
) -> LxResult<()> {
    let encoded = urlencoding::encode(file_name);
    let url = format!("https://graph.microsoft.com/v1.0/me/drive/root:/LXMusicMe/{encoded}:/content");
    let resp = http
        .inner()
        .put(&url)
        .bearer_auth(access_token)
        .header(CONTENT_TYPE, "application/json")
        .body(json_payload.to_string())
        .send()
        .await?;
    if !resp.status().is_success() {
        return Err(LxError::Network(format!(
            "OneDrive 上传失败: HTTP {}",
            resp.status().as_u16()
        )));
    }
    Ok(())
}

async fn onedrive_download(
    http: &HttpClient,
    access_token: &str,
    file_name: &str,
) -> LxResult<String> {
    let encoded = urlencoding::encode(file_name);
    let url = format!("https://graph.microsoft.com/v1.0/me/drive/root:/LXMusicMe/{encoded}:/content");
    let resp = http
        .inner()
        .get(&url)
        .bearer_auth(access_token)
        .send()
        .await?;
    if !resp.status().is_success() {
        return Err(LxError::Network(format!(
            "OneDrive 下载失败: HTTP {}",
            resp.status().as_u16()
        )));
    }
    Ok(resp.text().await?)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_s3_sigv4_generation() {
        let (url, amz_date, payload_hash, auth) = build_s3_sigv4_headers(
            "PUT",
            "https://s3.us-east-1.amazonaws.com",
            "us-east-1",
            "my-bucket",
            "lx/backup.json",
            "AKIAEXAMPLE",
            "SECRETEXAMPLE",
            true,
            b"{\"ok\":true}",
        )
        .unwrap();
        assert_eq!(url, "https://s3.us-east-1.amazonaws.com/my-bucket/lx/backup.json");
        assert!(amz_date.ends_with('Z'));
        assert_eq!(payload_hash.len(), 64);
        assert!(auth.starts_with("AWS4-HMAC-SHA256 Credential=AKIAEXAMPLE/"));
    }

    #[test]
    fn test_full_backup_roundtrip() {
        let db1 = Database::open_in_memory().unwrap();
        db1.create_playlist("测试歌单", None, None).unwrap();
        db1.add_search_history("晴天").unwrap();
        db1.add_dislike_rule(Some("广告"), None).unwrap();
        let snap = create_full_snapshot(&db1).unwrap();
        let json = serde_json::to_string(&snap).unwrap();

        let db2 = Database::open_in_memory().unwrap();
        let summary = restore_full_snapshot(&db2, &json).unwrap();
        assert!(summary.settings_restored);
        assert_eq!(summary.playlists_restored, 3); // default + love + 测试歌单
        assert_eq!(summary.dislikes_restored, 1);
    }
}
