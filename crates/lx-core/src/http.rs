use crate::error::{LxError, LxResult};
use reqwest::header::{HeaderMap, HeaderName, HeaderValue, USER_AGENT};
use reqwest::{Client, Proxy};
use std::collections::HashMap;
use std::sync::RwLock;
use std::time::Duration;

const DEFAULT_UA: &str = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36";

pub struct HttpClient {
    client: RwLock<Client>,
}

impl HttpClient {
    pub fn new(proxy_url: Option<&str>) -> LxResult<Self> {
        let client = Self::build_client(proxy_url)?;
        Ok(Self {
            client: RwLock::new(client),
        })
    }

    fn build_client(proxy_url: Option<&str>) -> LxResult<Client> {
        let mut builder = Client::builder()
            .timeout(Duration::from_secs(20))
            .connect_timeout(Duration::from_secs(10))
            .pool_idle_timeout(Duration::from_secs(15))
            .pool_max_idle_per_host(4)
            .tcp_keepalive(Duration::from_secs(20))
            .user_agent(DEFAULT_UA)
            .gzip(true)
            .deflate(true);

        if let Some(proxy_str) = proxy_url.filter(|s| !s.trim().is_empty()) {
            let proxy = Proxy::all(proxy_str)
                .map_err(|e| LxError::InvalidInput(format!("Invalid proxy URL: {e}")))?;
            builder = builder.proxy(proxy);
        } else {
            // Never inherit stale/broken environment proxies when direct mode is selected
            builder = builder.no_proxy();
        }

        builder.build().map_err(LxError::from)
    }

    pub fn set_proxy(&self, proxy_url: Option<&str>) -> LxResult<()> {
        let new_client = Self::build_client(proxy_url)?;
        let mut guard = self.client.write().unwrap();
        *guard = new_client;
        Ok(())
    }

    pub fn inner(&self) -> Client {
        self.client.read().unwrap().clone()
    }

    pub async fn get_json(
        &self,
        url: &str,
        headers: Option<&[(&str, &str)]>,
    ) -> LxResult<serde_json::Value> {
        let text = self.get_text(url, headers).await?;
        serde_json::from_str(&text).map_err(|e| {
            LxError::Serde(format!(
                "JSON parse failed for {url}: {e} (snippet: {})",
                &text.chars().take(120).collect::<String>()
            ))
        })
    }

    pub async fn get_text(
        &self,
        url: &str,
        headers: Option<&[(&str, &str)]>,
    ) -> LxResult<String> {
        let client = self.inner();
        let mut req = client.get(url);
        if let Some(hdrs) = headers {
            req = req.headers(to_header_map(hdrs));
        }
        let resp = req.send().await?;
        Ok(resp.text().await?)
    }

    pub async fn get_bytes(
        &self,
        url: &str,
        headers: Option<&[(&str, &str)]>,
    ) -> LxResult<Vec<u8>> {
        let client = self.inner();
        let mut req = client.get(url);
        if let Some(hdrs) = headers {
            req = req.headers(to_header_map(hdrs));
        }
        let resp = req.send().await?;
        Ok(resp.bytes().await?.to_vec())
    }

    pub async fn post_json(
        &self,
        url: &str,
        body: &serde_json::Value,
        headers: Option<&[(&str, &str)]>,
    ) -> LxResult<serde_json::Value> {
        let client = self.inner();
        let mut req = client.post(url).json(body);
        if let Some(hdrs) = headers {
            req = req.headers(to_header_map(hdrs));
        }
        let resp = req.send().await?;
        let text = resp.text().await?;
        serde_json::from_str(&text).map_err(|e| {
            LxError::Serde(format!(
                "POST JSON parse failed for {url}: {e} (snippet: {})",
                &text.chars().take(120).collect::<String>()
            ))
        })
    }

    pub async fn post_form(
        &self,
        url: &str,
        form: &[(&str, &str)],
        headers: Option<&[(&str, &str)]>,
    ) -> LxResult<serde_json::Value> {
        let client = self.inner();
        let mut req = client.post(url).form(form);
        if let Some(hdrs) = headers {
            req = req.headers(to_header_map(hdrs));
        }
        let resp = req.send().await?;
        let text = resp.text().await?;
        serde_json::from_str(&text).map_err(|e| {
            LxError::Serde(format!(
                "POST form JSON parse failed for {url}: {e} (snippet: {})",
                &text.chars().take(120).collect::<String>()
            ))
        })
    }

    /// Generic request used by QuickJS `lx.request(...)`.
    pub async fn raw_request(
        &self,
        method: &str,
        url: &str,
        headers: HashMap<String, String>,
        body: Option<String>,
        form: Option<HashMap<String, String>>,
        timeout_ms: Option<u64>,
    ) -> LxResult<RawHttpResponse> {
        let client = self.inner();
        let method = reqwest::Method::from_bytes(method.to_uppercase().as_bytes())
            .unwrap_or(reqwest::Method::GET);
        let mut req = client.request(method, url);

        if let Some(ms) = timeout_ms {
            req = req.timeout(Duration::from_millis(ms.min(60_000)));
        }

        let mut hdr_map = HeaderMap::new();
        let mut has_ua = false;
        let mut has_ct = false;
        for (k, v) in &headers {
            if k.eq_ignore_ascii_case("user-agent") {
                has_ua = true;
            }
            if k.eq_ignore_ascii_case("content-type") {
                has_ct = true;
            }
            if let (Ok(name), Ok(val)) = (
                HeaderName::from_bytes(k.as_bytes()),
                HeaderValue::from_str(v),
            ) {
                hdr_map.insert(name, val);
            }
        }
        if !has_ua {
            hdr_map.insert(USER_AGENT, HeaderValue::from_static(DEFAULT_UA));
        }
        if !has_ct && body.is_some() && form.is_none() {
            if let Some(ref b) = body {
                let trimmed = b.trim_start();
                if trimmed.starts_with('{') || trimmed.starts_with('[') {
                    hdr_map.insert(
                        reqwest::header::CONTENT_TYPE,
                        HeaderValue::from_static("application/json"),
                    );
                }
            }
        }
        req = req.headers(hdr_map);

        if let Some(f) = form {
            req = req.form(&f);
        } else if let Some(b) = body {
            req = req.body(b);
        }

        let resp = req.send().await?;
        let status = resp.status().as_u16();
        let status_message = resp
            .status()
            .canonical_reason()
            .unwrap_or("")
            .to_string();
        let mut resp_headers = HashMap::new();
        for (k, v) in resp.headers() {
            if let Ok(vs) = v.to_str() {
                resp_headers.insert(k.as_str().to_lowercase(), vs.to_string());
            }
        }
        let raw_bytes = resp.bytes().await?.to_vec();
        let body_text = String::from_utf8_lossy(&raw_bytes).to_string();

        Ok(RawHttpResponse {
            status_code: status,
            status_message,
            headers: resp_headers,
            body_text,
            bytes_len: raw_bytes.len(),
        })
    }
}

#[derive(Debug, Clone)]
pub struct RawHttpResponse {
    pub status_code: u16,
    pub status_message: String,
    pub headers: HashMap<String, String>,
    pub body_text: String,
    pub bytes_len: usize,
}

fn to_header_map(hdrs: &[(&str, &str)]) -> HeaderMap {
    let mut map = HeaderMap::new();
    for (k, v) in hdrs {
        if let (Ok(name), Ok(val)) = (
            HeaderName::from_bytes(k.as_bytes()),
            HeaderValue::from_str(v),
        ) {
            map.insert(name, val);
        }
    }
    map
}
