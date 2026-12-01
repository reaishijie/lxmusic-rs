use crate::db::Database;
use crate::error::{LxError, LxResult};
use futures::{SinkExt, StreamExt};
use std::net::UdpSocket;
use std::sync::{Arc, Mutex};
use tokio::net::TcpListener;
use tokio::sync::oneshot;
use tokio_tungstenite::{accept_async, connect_async, tungstenite::Message};

/// Holds the running LAN WebSocket sync server state.
pub struct SyncServerState {
    shutdown_tx: Option<oneshot::Sender<()>>,
    listen_url: Option<String>,
}

impl SyncServerState {
    pub fn new() -> Self {
        Self {
            shutdown_tx: None,
            listen_url: None,
        }
    }

    pub fn active_url(&self) -> Option<String> {
        self.listen_url.clone()
    }

    pub fn stop(&mut self) {
        if let Some(tx) = self.shutdown_tx.take() {
            let _ = tx.send(());
        }
        self.listen_url = None;
    }
}

/// Detect the machine's primary LAN IPv4 address (no packets actually leave the network).
fn detect_lan_ip() -> String {
    if let Ok(sock) = UdpSocket::bind("0.0.0.0:0") {
        if sock.connect("8.8.8.8:80").is_ok() {
            if let Ok(addr) = sock.local_addr() {
                return addr.ip().to_string();
            }
        }
    }
    "127.0.0.1".to_string()
}

/// Start a built-in LAN WebSocket sync server so phones / other desktops can sync directly.
pub async fn start_sync_server(
    db: Arc<Database>,
    state: Arc<Mutex<SyncServerState>>,
    port: u16,
    auth_code: String,
) -> LxResult<String> {
    // Stop any previous instance first
    {
        let mut guard = state.lock().unwrap();
        guard.stop();
    }

    let listener = TcpListener::bind(("0.0.0.0", port))
        .await
        .map_err(|e| LxError::Sync(format!("无法监听端口 {port}: {e}")))?;

    let ip = detect_lan_ip();
    let ws_url = format!("ws://{ip}:{port}");
    let (shutdown_tx, mut shutdown_rx) = oneshot::channel::<()>();

    {
        let mut guard = state.lock().unwrap();
        guard.shutdown_tx = Some(shutdown_tx);
        guard.listen_url = Some(ws_url.clone());
    }

    let state_for_task = state.clone();
    tokio::spawn(async move {
        loop {
            tokio::select! {
                _ = &mut shutdown_rx => {
                    break;
                }
                accept_res = listener.accept() => {
                    let Ok((stream, _peer)) = accept_res else { continue };
                    let db_c = db.clone();
                    let auth_c = auth_code.clone();
                    tokio::spawn(async move {
                        let Ok(mut ws) = accept_async(stream).await else { return };
                        if let Some(Ok(Message::Text(text))) = ws.next().await {
                            let reply = handle_sync_message(&db_c, &auth_c, text.as_str());
                            let _ = ws.send(Message::Text(reply.into())).await;
                        }
                        let _ = ws.close(None).await;
                    });
                }
            }
        }
        let mut guard = state_for_task.lock().unwrap();
        guard.listen_url = None;
    });

    Ok(ws_url)
}

fn handle_sync_message(db: &Database, expected_auth: &str, raw: &str) -> String {
    let val: serde_json::Value = match serde_json::from_str(raw) {
        Ok(v) => v,
        Err(e) => {
            return serde_json::json!({ "ok": false, "error": format!("JSON 无效: {e}") }).to_string();
        }
    };

    let client_auth = val.get("auth").and_then(|v| v.as_str()).unwrap_or("");
    if !expected_auth.is_empty() && client_auth != expected_auth {
        return serde_json::json!({ "ok": false, "error": "连接码不正确" }).to_string();
    }

    let mode = val.get("mode").and_then(|v| v.as_str()).unwrap_or("merge");
    if (mode == "push" || mode == "merge") && val.get("payload").is_some() {
        if let Some(payload) = val.get("payload") {
            let _ = db.import_playlists_json(&payload.to_string());
        }
    }

    match db.export_all_playlists_json() {
        Ok(snapshot) => {
            let payload_val = serde_json::from_str::<serde_json::Value>(&snapshot)
                .unwrap_or_else(|_| serde_json::json!([]));
            serde_json::json!({
                "ok": true,
                "payload": payload_val
            })
            .to_string()
        }
        Err(e) => serde_json::json!({ "ok": false, "error": e.to_string() }).to_string(),
    }
}

/// Lightweight WebSocket playlist sync client (push/pull/merge playlist JSON snapshots).
pub async fn sync_with_server(
    db: Arc<Database>,
    server_url: &str,
    auth_code: &str,
    mode: &str,
) -> LxResult<String> {
    let trimmed = server_url.trim();
    if trimmed.is_empty() {
        return Err(LxError::InvalidInput("请先填写同步服务器地址".into()));
    }

    let url = if trimmed.starts_with("ws://") || trimmed.starts_with("wss://") {
        trimmed.to_string()
    } else if trimmed.starts_with("https://") {
        trimmed.replacen("https://", "wss://", 1)
    } else if trimmed.starts_with("http://") {
        trimmed.replacen("http://", "ws://", 1)
    } else {
        format!("ws://{trimmed}")
    };

    let (mut ws_stream, _) = connect_async(&url)
        .await
        .map_err(|e| LxError::Sync(format!("连接同步服务器失败: {e}")))?;

    let snapshot = db.export_all_playlists_json()?;
    let handshake = serde_json::json!({
        "action": "sync",
        "mode": mode,
        "auth": auth_code,
        "payload": serde_json::from_str::<serde_json::Value>(&snapshot)?
    });

    ws_stream
        .send(Message::Text(handshake.to_string().into()))
        .await
        .map_err(|e| LxError::Sync(format!("发送同步数据失败: {e}")))?;

    if let Some(Ok(Message::Text(reply))) = ws_stream.next().await {
        if let Ok(val) = serde_json::from_str::<serde_json::Value>(reply.as_str()) {
            if val.get("ok").and_then(|v| v.as_bool()) == Some(false) {
                let err = val
                    .get("error")
                    .and_then(|v| v.as_str())
                    .unwrap_or("服务端拒绝同步");
                let _ = ws_stream.close(None).await;
                return Err(LxError::Sync(err.to_string()));
            }
            if let Some(remote_payload) = val.get("payload") {
                if mode == "pull" || mode == "merge" {
                    let imported = db.import_playlists_json(&remote_payload.to_string())?;
                    let _ = ws_stream.close(None).await;
                    return Ok(format!("双向同步成功，已合并 {imported} 个歌单"));
                }
            }
        }
        let _ = ws_stream.close(None).await;
        return Ok("同步完成".into());
    }

    let _ = ws_stream.close(None).await;
    Ok("已发送同步数据".into())
}
