use crate::db::Database;
use crate::error::{LxError, LxResult};
use futures::{SinkExt, StreamExt};
use std::sync::Arc;
use tokio_tungstenite::{connect_async, tungstenite::Message};

/// Lightweight WebSocket playlist sync client (push/pull playlist JSON snapshots).
pub async fn sync_with_server(
    db: Arc<Database>,
    server_url: &str,
    auth_code: &str,
    mode: &str,
) -> LxResult<String> {
    let url = if server_url.starts_with("ws://") || server_url.starts_with("wss://") {
        server_url.to_string()
    } else if server_url.starts_with("https://") {
        server_url.replacen("https://", "wss://", 1)
    } else if server_url.starts_with("http://") {
        server_url.replacen("http://", "ws://", 1)
    } else {
        format!("ws://{server_url}")
    };

    let (mut ws_stream, _) = connect_async(&url)
        .await
        .map_err(|e| LxError::Sync(format!("WebSocket connect failed: {e}")))?;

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
        .map_err(|e| LxError::Sync(format!("Send failed: {e}")))?;

    if let Some(Ok(Message::Text(reply))) = ws_stream.next().await {
        if let Ok(val) = serde_json::from_str::<serde_json::Value>(reply.as_str()) {
            if let Some(remote_payload) = val.get("payload") {
                if mode == "pull" || mode == "merge" {
                    let imported = db.import_playlists_json(&remote_payload.to_string())?;
                    let _ = ws_stream.close(None).await;
                    return Ok(format!("同步成功，已合并 {imported} 个歌单"));
                }
            }
        }
        let _ = ws_stream.close(None).await;
        return Ok("同步完成".into());
    }

    let _ = ws_stream.close(None).await;
    Ok("已发送同步数据".into())
}
