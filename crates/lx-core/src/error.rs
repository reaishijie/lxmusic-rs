use thiserror::Error;

#[derive(Debug, Error)]
pub enum LxError {
    #[error("Network error: {0}")]
    Network(String),

    #[error("Database error: {0}")]
    Database(String),

    #[error("Source API error ({source_id}): {message}")]
    SourceApi { source_id: String, message: String },

    #[error("User API script error: {0}")]
    UserApi(String),

    #[error("Crypto error: {0}")]
    Crypto(String),

    #[error("IO error: {0}")]
    Io(String),

    #[error("Serialization error: {0}")]
    Serde(String),

    #[error("Not found: {0}")]
    NotFound(String),

    #[error("Invalid input: {0}")]
    InvalidInput(String),

    #[error("Sync error: {0}")]
    Sync(String),
}

pub type LxResult<T> = Result<T, LxError>;

impl From<reqwest::Error> for LxError {
    fn from(e: reqwest::Error) -> Self {
        LxError::Network(e.to_string())
    }
}

impl From<rusqlite::Error> for LxError {
    fn from(e: rusqlite::Error) -> Self {
        LxError::Database(e.to_string())
    }
}

impl From<std::io::Error> for LxError {
    fn from(e: std::io::Error) -> Self {
        LxError::Io(e.to_string())
    }
}

impl From<serde_json::Error> for LxError {
    fn from(e: serde_json::Error) -> Self {
        LxError::Serde(e.to_string())
    }
}
