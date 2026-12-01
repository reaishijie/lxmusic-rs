use crate::crypto::{
    aes_128_cbc_encrypt, aes_128_ecb_encrypt, md5_hex, rsa_encrypt_no_padding, zlib_deflate,
    zlib_inflate,
};
use crate::error::{LxError, LxResult};
use crate::http::HttpClient;
use crate::models::{MusicTrack, Quality, UserApiInfo, UserApiSourceCap};
use base64::Engine;
use once_cell::sync::Lazy;
use rand::RngCore;
use regex::Regex;
use rquickjs::{
    async_with, AsyncContext, AsyncRuntime, CatchResultExt, Function, Promise, Value,
};
use std::collections::HashMap;
use std::sync::Arc;
use tokio::sync::{mpsc, oneshot, RwLock};

static HEADER_COMMENT_RE: Lazy<Regex> = Lazy::new(|| Regex::new(r"^/\*[\s\S]+?\*/").unwrap());
static META_LINE_RE: Lazy<Regex> = Lazy::new(|| Regex::new(r"^\s*\*?\s*@(\w+)\s+(.+)$").unwrap());

#[derive(Debug, Clone)]
pub struct ParsedScriptMeta {
    pub name: String,
    pub description: String,
    pub author: String,
    pub homepage: String,
    pub version: String,
}

/// Parse LX Music custom source script header comment (`@name`, `@description`, `@version`, `@author`, `@homepage`).
pub fn parse_script_header(script: &str) -> LxResult<ParsedScriptMeta> {
    let trimmed = script.trim_start_matches('\u{feff}').trim_start();
    let header = HEADER_COMMENT_RE
        .find(trimmed)
        .map(|m| m.as_str())
        .ok_or_else(|| LxError::InvalidInput("无效的自定义音源脚本：缺少头部注释块 /* ... */".into()))?;

    let mut map: HashMap<String, String> = HashMap::new();
    for line in header.lines() {
        if let Some(cap) = META_LINE_RE.captures(line) {
            let key = cap[1].to_lowercase();
            let val = cap[2].trim().to_string();
            map.insert(key, val);
        }
    }

    let name = map
        .get("name")
        .cloned()
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| format!("自定义音源_{}", chrono::Utc::now().timestamp()));

    Ok(ParsedScriptMeta {
        name,
        description: map.get("description").cloned().unwrap_or_default(),
        author: map.get("author").cloned().unwrap_or_default(),
        homepage: map.get("homepage").cloned().unwrap_or_default(),
        version: map.get("version").cloned().unwrap_or_else(|| "1.0.0".into()),
    })
}

enum RuntimeCmd {
    LoadScript {
        info: UserApiInfo,
        script: String,
        reply: oneshot::Sender<LxResult<Vec<UserApiSourceCap>>>,
    },
    RequestMusicUrl {
        source: String,
        quality: String,
        music_info_json: String,
        reply: oneshot::Sender<LxResult<String>>,
    },
    Unload {
        reply: oneshot::Sender<()>,
    },
}

/// Thread-safe handle to a dedicated QuickJS worker thread running LX Music v2 user scripts.
pub struct UserApiRuntime {
    tx: mpsc::UnboundedSender<RuntimeCmd>,
    active_caps: Arc<RwLock<Vec<UserApiSourceCap>>>,
    active_id: Arc<RwLock<Option<String>>>,
}

impl UserApiRuntime {
    pub fn new(http: Arc<HttpClient>) -> Self {
        let (tx, rx) = mpsc::unbounded_channel();
        let active_caps = Arc::new(RwLock::new(Vec::new()));
        let active_id = Arc::new(RwLock::new(None));

        std::thread::Builder::new()
            .name("lx-quickjs-runtime".into())
            .spawn(move || {
                let rt = tokio::runtime::Builder::new_current_thread()
                    .enable_all()
                    .build()
                    .expect("Failed to build QuickJS local tokio runtime");
                rt.block_on(run_js_worker(rx, http));
            })
            .expect("Failed to spawn QuickJS worker thread");

        Self {
            tx,
            active_caps,
            active_id,
        }
    }

    pub async fn load_script(&self, info: UserApiInfo, script: String) -> LxResult<Vec<UserApiSourceCap>> {
        let (reply_tx, reply_rx) = oneshot::channel();
        let id = info.id.clone();
        self.tx
            .send(RuntimeCmd::LoadScript {
                info,
                script,
                reply: reply_tx,
            })
            .map_err(|_| LxError::UserApi("JS runtime worker stopped".into()))?;

        let caps = reply_rx
            .await
            .map_err(|_| LxError::UserApi("JS runtime worker dropped reply".into()))??;

        *self.active_caps.write().await = caps.clone();
        *self.active_id.write().await = Some(id);
        Ok(caps)
    }

    pub async fn unload(&self) {
        let (reply_tx, reply_rx) = oneshot::channel();
        let _ = self.tx.send(RuntimeCmd::Unload { reply: reply_tx });
        let _ = reply_rx.await;
        *self.active_caps.write().await = Vec::new();
        *self.active_id.write().await = None;
    }

    pub async fn active_capabilities(&self) -> Vec<UserApiSourceCap> {
        self.active_caps.read().await.clone()
    }

    pub async fn supports_source(&self, source: &str) -> bool {
        self.active_caps
            .read()
            .await
            .iter()
            .any(|c| c.source == source && c.actions.iter().any(|a| a == "musicUrl"))
    }

    pub async fn request_music_url(
        &self,
        track: &MusicTrack,
        quality: &Quality,
    ) -> LxResult<String> {
        let music_info_json = serde_json::to_string(&track.to_lx_script_music_info())?;
        let (reply_tx, reply_rx) = oneshot::channel();
        self.tx
            .send(RuntimeCmd::RequestMusicUrl {
                source: track.source.as_str().to_string(),
                quality: quality.as_str().to_string(),
                music_info_json,
                reply: reply_tx,
            })
            .map_err(|_| LxError::UserApi("JS runtime worker stopped".into()))?;

        reply_rx
            .await
            .map_err(|_| LxError::UserApi("JS runtime worker dropped reply".into()))?
    }
}

async fn run_js_worker(mut rx: mpsc::UnboundedReceiver<RuntimeCmd>, http: Arc<HttpClient>) {
    let mut current_rt: Option<(AsyncRuntime, AsyncContext)> = None;

    while let Some(cmd) = rx.recv().await {
        match cmd {
            RuntimeCmd::Unload { reply } => {
                current_rt = None;
                let _ = reply.send(());
            }
            RuntimeCmd::LoadScript {
                info,
                script,
                reply,
            } => {
                current_rt = None;
                match init_script_context(&info, &script, http.clone()).await {
                    Ok((rt, ctx, caps)) => {
                        current_rt = Some((rt, ctx));
                        let _ = reply.send(Ok(caps));
                    }
                    Err(e) => {
                        let _ = reply.send(Err(e));
                    }
                }
            }
            RuntimeCmd::RequestMusicUrl {
                source,
                quality,
                music_info_json,
                reply,
            } => {
                let Some((_, ref ctx)) = current_rt else {
                    let _ = reply.send(Err(LxError::UserApi("未启用任何自定义音源脚本".into())));
                    continue;
                };
                let res = invoke_music_url(ctx, &source, &quality, &music_info_json).await;
                let _ = reply.send(res);
            }
        }
    }
}

const LX_SHIM_JS: &str = r#"
(function() {
  const EVENT_NAMES = {
    request: 'request',
    inited: 'inited',
    updateAlert: 'updateAlert',
  };
  let requestHandler = null;
  let initedData = null;

  globalThis.console = globalThis.console || {
    log: function() {},
    warn: function() {},
    error: function() {},
    info: function() {},
  };

  let __timerSeq = 1;
  const __activeTimers = new Set();
  globalThis.setTimeout = function(fn, ms) {
    const id = __timerSeq++;
    const args = Array.prototype.slice.call(arguments, 2);
    const delay = Math.max(0, Number(ms) || 0);
    __activeTimers.add(id);
    __lx_sleep_timer(id, delay).then((fired) => {
      if (fired && __activeTimers.has(id)) {
        __activeTimers.delete(id);
        try {
          if (typeof fn === 'function') fn.apply(globalThis, args);
        } catch (_) {}
      }
    });
    return id;
  };
  globalThis.clearTimeout = function(id) {
    const numId = Number(id) || 0;
    if (__activeTimers.delete(numId)) {
      __lx_cancel_timer(numId);
    }
  };
  globalThis.setInterval = function(fn, ms) {
    const id = __timerSeq++;
    const delay = Math.max(10, Number(ms) || 10);
    __activeTimers.add(id);
    function tick() {
      if (!__activeTimers.has(id)) return;
      __lx_sleep_timer(id, delay).then((fired) => {
        if (fired && __activeTimers.has(id)) {
          try { if (typeof fn === 'function') fn(); } catch (_) {}
          tick();
        }
      });
    }
    tick();
    return id;
  };
  globalThis.clearInterval = globalThis.clearTimeout;

  if (typeof globalThis.URLSearchParams === 'undefined') {
    globalThis.URLSearchParams = class URLSearchParams {
      constructor(init) {
        this._pairs = [];
        if (typeof init === 'string') {
          const s = init.replace(/^\?/, '');
          if (s) {
            for (const part of s.split('&')) {
              const idx = part.indexOf('=');
              if (idx >= 0) {
                this._pairs.push([decodeURIComponent(part.slice(0, idx).replace(/\+/g, ' ')), decodeURIComponent(part.slice(idx + 1).replace(/\+/g, ' '))]);
              } else {
                this._pairs.push([decodeURIComponent(part.replace(/\+/g, ' ')), '']);
              }
            }
          }
        } else if (init && typeof init === 'object') {
          for (const k of Object.keys(init)) {
            this._pairs.push([String(k), String(init[k])]);
          }
        }
      }
      append(k, v) { this._pairs.push([String(k), String(v)]); }
      set(k, v) { this.delete(k); this.append(k, v); }
      delete(k) { this._pairs = this._pairs.filter((p) => p[0] !== String(k)); }
      get(k) { const f = this._pairs.find((p) => p[0] === String(k)); return f ? f[1] : null; }
      has(k) { return this._pairs.some((p) => p[0] === String(k)); }
      toString() { return this._pairs.map((p) => encodeURIComponent(p[0]) + '=' + encodeURIComponent(p[1])).join('&'); }
    };
  }

  globalThis.atob = function(b64) { return __lx_base64_decode(String(b64)); };
  globalThis.btoa = function(str) { return __lx_base64_encode(String(str)); };

  globalThis.lx = {
    EVENT_NAMES,
    version: '2.0.0',
    env: 'desktop',
    currentScriptInfo: JSON.parse(__lx_script_info_json),
    on(eventName, handler) {
      if (eventName === EVENT_NAMES.request) {
        requestHandler = handler;
        return Promise.resolve();
      }
      return Promise.reject(new Error('Unsupported event: ' + eventName));
    },
    send(eventName, data) {
      if (eventName === EVENT_NAMES.inited) {
        initedData = data;
        __lx_on_inited(JSON.stringify(data || {}));
        return Promise.resolve();
      }
      if (eventName === EVENT_NAMES.updateAlert) {
        return Promise.resolve();
      }
      return Promise.reject(new Error('Unsupported event: ' + eventName));
    },
    request(url, options, callback) {
      if (typeof options === 'function') {
        callback = options;
        options = {};
      }
      const opts = options || {};
      const method = (opts.method || 'get').toUpperCase();
      const headers = opts.headers || {};
      let body = null;
      if (opts.body !== undefined && opts.body !== null) {
        body = typeof opts.body === 'string' ? opts.body : JSON.stringify(opts.body);
      }
      const form = opts.form ? JSON.stringify(opts.form) : '';
      const timeout = typeof opts.timeout === 'number' ? opts.timeout : 30000;
      let cancelled = false;

      __lx_native_http(
        String(url),
        method,
        JSON.stringify(headers),
        body === null ? '' : body,
        form,
        timeout
      ).then((rawJson) => {
        if (cancelled) return;
        const res = JSON.parse(rawJson);
        if (res.error) {
          callback && callback(new Error(res.error), null, null);
          return;
        }
        let parsedBody = res.body;
        try { parsedBody = JSON.parse(res.body); } catch (_) {}
        const respObj = {
          statusCode: res.statusCode,
          statusMessage: res.statusMessage,
          headers: res.headers,
          bytes: res.bytes,
          body: parsedBody,
          raw: res.body,
        };
        callback && callback(null, respObj, parsedBody);
      }).catch((err) => {
        if (cancelled) return;
        callback && callback(err, null, null);
      });

      return function cancel() {
        cancelled = true;
      };
    },
    utils: {
      crypto: {
        md5(str) {
          return __lx_md5(String(str));
        },
        randomBytes(size) {
          return JSON.parse(__lx_random_bytes(Number(size) || 16));
        },
        aesEncrypt(data, mode, key, iv) {
          const dataStr = typeof data === 'string' ? data : JSON.stringify(data);
          const keyStr = typeof key === 'string' ? key : String(key);
          const ivStr = typeof iv === 'string' ? iv : String(iv || '');
          return __lx_aes_encrypt(dataStr, String(mode), keyStr, ivStr);
        },
        rsaEncrypt(data, key) {
          const dataStr = typeof data === 'string' ? data : String(data);
          return __lx_rsa_encrypt(dataStr, String(key));
        },
      },
      buffer: {
        from(data, encoding) {
          if (typeof data === 'string') {
            if (encoding === 'base64') return __lx_base64_decode(data);
            return data;
          }
          return data;
        },
        bufToString(buf, format) {
          const s = typeof buf === 'string' ? buf : String(buf);
          if (format === 'base64') return __lx_base64_encode(s);
          if (format === 'hex') return __lx_hex_encode(s);
          return s;
        },
      },
      zlib: {
        inflate(buf) {
          try {
            return Promise.resolve(__lx_zlib_inflate(String(buf)));
          } catch (e) {
            return Promise.reject(e);
          }
        },
        deflate(data) {
          try {
            return Promise.resolve(__lx_zlib_deflate(String(data)));
          } catch (e) {
            return Promise.reject(e);
          }
        },
      },
    },
  };

  globalThis.__lx_dispatch_request = function(source, action, type, musicInfoJson) {
    if (!requestHandler) {
      return Promise.reject(new Error('Script did not register lx.on(request, handler)'));
    }
    const musicInfo = JSON.parse(musicInfoJson);
    return Promise.resolve(requestHandler({
      source,
      action,
      info: { type, musicInfo },
    })).then((res) => {
      if (typeof res === 'string') return res;
      if (res && typeof res.url === 'string') return res.url;
      throw new Error('Invalid response from custom source script');
    });
  };
})();
"#;

async fn init_script_context(
    info: &UserApiInfo,
    script: &str,
    http: Arc<HttpClient>,
) -> LxResult<(AsyncRuntime, AsyncContext, Vec<UserApiSourceCap>)> {
    let rt = AsyncRuntime::new().map_err(|e| LxError::UserApi(format!("QuickJS runtime: {e}")))?;
    let ctx = AsyncContext::full(&rt)
        .await
        .map_err(|e| LxError::UserApi(format!("QuickJS context: {e}")))?;

    let inited_caps: Arc<std::sync::Mutex<Option<String>>> =
        Arc::new(std::sync::Mutex::new(None));
    let inited_caps_clone = inited_caps.clone();

    let script_info_json = serde_json::to_string(&serde_json::json!({
        "name": info.name,
        "description": info.description,
        "version": info.version,
        "author": info.author,
        "homepage": info.homepage,
        "rawScript": script,
    }))?;

    let script_owned = script.to_string();

    ctx.with(|ctx| {
        let globals = ctx.globals();
        globals
            .set("__lx_script_info_json", script_info_json)
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        globals
            .set(
                "__lx_on_inited",
                Function::new(ctx.clone(), move |json: String| {
                    *inited_caps_clone.lock().unwrap() = Some(json);
                })
                .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        globals
            .set(
                "__lx_md5",
                Function::new(ctx.clone(), |s: String| md5_hex(s.as_bytes()))
                    .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        globals
            .set(
                "__lx_base64_encode",
                Function::new(ctx.clone(), |s: String| {
                    base64::engine::general_purpose::STANDARD.encode(s.as_bytes())
                })
                .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        globals
            .set(
                "__lx_base64_decode",
                Function::new(ctx.clone(), |s: String| {
                    base64::engine::general_purpose::STANDARD
                        .decode(s)
                        .map(|b| String::from_utf8_lossy(&b).to_string())
                        .unwrap_or_default()
                })
                .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        globals
            .set(
                "__lx_hex_encode",
                Function::new(ctx.clone(), |s: String| hex::encode(s.as_bytes()))
                    .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        globals
            .set(
                "__lx_random_bytes",
                Function::new(ctx.clone(), |size: usize| {
                    let mut buf = vec![0u8; size.min(1024)];
                    rand::thread_rng().fill_bytes(&mut buf);
                    serde_json::to_string(&buf).unwrap_or_else(|_| "[]".into())
                })
                .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        globals
            .set(
                "__lx_aes_encrypt",
                Function::new(
                    ctx.clone(),
                    |data: String, mode: String, key: String, iv: String| {
                        let res = if mode.to_lowercase().contains("ecb") {
                            aes_128_ecb_encrypt(data.as_bytes(), key.as_bytes())
                        } else {
                            aes_128_cbc_encrypt(data.as_bytes(), key.as_bytes(), iv.as_bytes())
                        };
                        res.map(|b| base64::engine::general_purpose::STANDARD.encode(b))
                            .unwrap_or_default()
                    },
                )
                .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        globals
            .set(
                "__lx_rsa_encrypt",
                Function::new(ctx.clone(), |data: String, pem: String| {
                    rsa_encrypt_no_padding(data.as_bytes(), &pem)
                        .map(|b| base64::engine::general_purpose::STANDARD.encode(b))
                        .unwrap_or_default()
                })
                .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        globals
            .set(
                "__lx_zlib_inflate",
                Function::new(ctx.clone(), |b64: String| {
                    let bytes = base64::engine::general_purpose::STANDARD
                        .decode(b64)
                        .unwrap_or_default();
                    zlib_inflate(&bytes)
                        .map(|b| String::from_utf8_lossy(&b).to_string())
                        .unwrap_or_default()
                })
                .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        globals
            .set(
                "__lx_zlib_deflate",
                Function::new(ctx.clone(), |s: String| {
                    zlib_deflate(s.as_bytes())
                        .map(|b| base64::engine::general_purpose::STANDARD.encode(b))
                        .unwrap_or_default()
                })
                .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        // Real async timer bridge for setTimeout / clearTimeout / setInterval
        let timers: Arc<std::sync::Mutex<HashMap<u32, oneshot::Sender<()>>>> =
            Arc::new(std::sync::Mutex::new(HashMap::new()));
        let timers_sleep = timers.clone();
        globals
            .set(
                "__lx_sleep_timer",
                Function::new(
                    ctx.clone(),
                    rquickjs::function::Async(move |id: u32, ms: u64| {
                        let timers = timers_sleep.clone();
                        async move {
                            let (tx, rx) = oneshot::channel::<()>();
                            timers.lock().unwrap().insert(id, tx);
                            let fired = tokio::select! {
                                _ = tokio::time::sleep(std::time::Duration::from_millis(ms)) => true,
                                _ = rx => false,
                            };
                            timers.lock().unwrap().remove(&id);
                            fired
                        }
                    }),
                )
                .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        let timers_cancel = timers.clone();
        globals
            .set(
                "__lx_cancel_timer",
                Function::new(ctx.clone(), move |id: u32| {
                    if let Some(tx) = timers_cancel.lock().unwrap().remove(&id) {
                        let _ = tx.send(());
                    }
                })
                .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        // Async HTTP bridge for `lx.request(...)`
        let http_clone = http.clone();
        globals
            .set(
                "__lx_native_http",
                Function::new(
                    ctx.clone(),
                    rquickjs::function::Async(
                        move |url: String,
                              method: String,
                              headers_json: String,
                              body: String,
                              form_json: String,
                              timeout_ms: u64| {
                            let http = http_clone.clone();
                            async move {
                                let headers: HashMap<String, String> =
                                    serde_json::from_str(&headers_json).unwrap_or_default();
                                let form: Option<HashMap<String, String>> = if form_json.is_empty()
                                {
                                    None
                                } else {
                                    serde_json::from_str(&form_json).ok()
                                };
                                let body_opt = if body.is_empty() { None } else { Some(body) };
                                match http
                                    .raw_request(&method, &url, headers, body_opt, form, Some(timeout_ms))
                                    .await
                                {
                                    Ok(resp) => serde_json::json!({
                                        "statusCode": resp.status_code,
                                        "statusMessage": resp.status_message,
                                        "headers": resp.headers,
                                        "bytes": resp.bytes_len,
                                        "body": resp.body_text,
                                    })
                                    .to_string(),
                                    Err(e) => serde_json::json!({ "error": e.to_string() }).to_string(),
                                }
                            }
                        },
                    ),
                )
                .map_err(|e| LxError::UserApi(e.to_string()))?,
            )
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        // Evaluate LX shim
        ctx.eval::<(), _>(LX_SHIM_JS)
            .catch(&ctx)
            .map_err(|e| LxError::UserApi(format!("LX shim init failed: {e}")))?;

        // Evaluate user script
        ctx.eval::<(), _>(script_owned)
            .catch(&ctx)
            .map_err(|e| LxError::UserApi(format!("Script evaluation failed: {e}")))?;

        Ok::<(), LxError>(())
    })
    .await?;

    // Drive pending async jobs (in case script calls async init before lx.send('inited', ...))
    rt.idle().await;

    let caps_json = inited_caps.lock().unwrap().clone();
    let mut caps = Vec::new();
    if let Some(json_str) = caps_json {
        if let Ok(val) = serde_json::from_str::<serde_json::Value>(&json_str) {
            if let Some(sources) = val.get("sources").and_then(|v| v.as_object()) {
                for (src_name, src_val) in sources {
                    let actions = src_val
                        .get("actions")
                        .and_then(|v| v.as_array())
                        .map(|a| {
                            a.iter()
                                .filter_map(|x| x.as_str().map(|s| s.to_string()))
                                .collect()
                        })
                        .unwrap_or_default();
                    let qualities = src_val
                        .get("qualitys")
                        .and_then(|v| v.as_array())
                        .map(|a| {
                            a.iter()
                                .filter_map(|x| x.as_str().map(|s| s.to_string()))
                                .collect()
                        })
                        .unwrap_or_default();
                    caps.push(UserApiSourceCap {
                        source: src_name.clone(),
                        actions,
                        qualities,
                    });
                }
            }
        }
    }

    Ok((rt, ctx, caps))
}

async fn invoke_music_url(
    ctx: &AsyncContext,
    source: &str,
    quality: &str,
    music_info_json: &str,
) -> LxResult<String> {
    let source = source.to_string();
    let quality = quality.to_string();
    let info_json = music_info_json.to_string();

    async_with!(ctx => |ctx| {
        let globals = ctx.globals();
        let dispatch: Function = globals
            .get("__lx_dispatch_request")
            .map_err(|e| LxError::UserApi(e.to_string()))?;

        let promise: Promise = dispatch
            .call((source, "musicUrl", quality, info_json))
            .catch(&ctx)
            .map_err(|e| LxError::UserApi(format!("Script call error: {e}")))?;

        let val: Value = promise
            .into_future()
            .await
            .catch(&ctx)
            .map_err(|e| LxError::UserApi(format!("Script promise rejected: {e}")))?;

        let url = val
            .as_string()
            .and_then(|s| s.to_string().ok())
            .ok_or_else(|| LxError::UserApi("Script did not return a URL string".into()))?;

        if !url.starts_with("http://") && !url.starts_with("https://") {
            return Err(LxError::UserApi(format!("Invalid audio URL returned: {url}")));
        }
        Ok(url)
    })
    .await
}
