use crate::error::{LxError, LxResult};
use aes::Aes128;
use base64::Engine;
use cipher::{block_padding::Pkcs7, BlockDecryptMut, BlockEncryptMut, KeyInit, KeyIvInit};
use flate2::{read::ZlibDecoder, write::ZlibEncoder, Compression};
use md5::{Digest as Md5Digest, Md5};
use num_bigint_dig::BigUint;
use pkcs8::DecodePublicKey;
use rsa::traits::PublicKeyParts;
use rsa::RsaPublicKey;
use sha1::Sha1;
use std::io::{Read, Write};

type Aes128CbcEnc = cbc::Encryptor<Aes128>;
type Aes128CbcDec = cbc::Decryptor<Aes128>;
type Aes128EcbEnc = ecb::Encryptor<Aes128>;
type Aes128EcbDec = ecb::Decryptor<Aes128>;

pub fn md5_hex(data: &[u8]) -> String {
    let mut hasher = Md5::new();
    hasher.update(data);
    hex::encode(hasher.finalize())
}

pub fn sha1_hex(data: &[u8]) -> String {
    let mut hasher = Sha1::new();
    hasher.update(data);
    hex::encode(hasher.finalize())
}

pub fn aes_128_cbc_encrypt(data: &[u8], key: &[u8], iv: &[u8]) -> LxResult<Vec<u8>> {
    let cipher = Aes128CbcEnc::new_from_slices(key, iv)
        .map_err(|e| LxError::Crypto(format!("AES-CBC init: {e}")))?;
    Ok(cipher.encrypt_padded_vec_mut::<Pkcs7>(data))
}

pub fn aes_128_cbc_decrypt(data: &[u8], key: &[u8], iv: &[u8]) -> LxResult<Vec<u8>> {
    let cipher = Aes128CbcDec::new_from_slices(key, iv)
        .map_err(|e| LxError::Crypto(format!("AES-CBC init: {e}")))?;
    cipher
        .decrypt_padded_vec_mut::<Pkcs7>(data)
        .map_err(|e| LxError::Crypto(format!("AES-CBC decrypt: {e}")))
}

pub fn aes_128_ecb_encrypt(data: &[u8], key: &[u8]) -> LxResult<Vec<u8>> {
    let cipher = Aes128EcbEnc::new_from_slice(key)
        .map_err(|e| LxError::Crypto(format!("AES-ECB init: {e}")))?;
    Ok(cipher.encrypt_padded_vec_mut::<Pkcs7>(data))
}

pub fn aes_128_ecb_decrypt(data: &[u8], key: &[u8]) -> LxResult<Vec<u8>> {
    let cipher = Aes128EcbDec::new_from_slice(key)
        .map_err(|e| LxError::Crypto(format!("AES-ECB init: {e}")))?;
    cipher
        .decrypt_padded_vec_mut::<Pkcs7>(data)
        .map_err(|e| LxError::Crypto(format!("AES-ECB decrypt: {e}")))
}

/// Raw RSA no-padding public encryption matching Node's `publicEncrypt({ key, padding: RSA_NO_PADDING }, buf)`.
pub fn rsa_encrypt_no_padding(data: &[u8], pem_public_key: &str) -> LxResult<Vec<u8>> {
    let pub_key = RsaPublicKey::from_public_key_pem(pem_public_key)
        .map_err(|e| LxError::Crypto(format!("RSA key parse: {e}")))?;
    let key_size = pub_key.size();
    if data.len() > key_size {
        return Err(LxError::Crypto("RSA input exceeds key size".into()));
    }
    let mut padded = vec![0u8; key_size - data.len()];
    padded.extend_from_slice(data);

    let m = BigUint::from_bytes_be(&padded);
    let e = BigUint::from_bytes_be(&pub_key.e().to_bytes_be());
    let n = BigUint::from_bytes_be(&pub_key.n().to_bytes_be());
    let c = m.modpow(&e, &n);
    let mut out = c.to_bytes_be();
    if out.len() < key_size {
        let mut prefix = vec![0u8; key_size - out.len()];
        prefix.extend_from_slice(&out);
        out = prefix;
    }
    Ok(out)
}

pub fn zlib_inflate(data: &[u8]) -> LxResult<Vec<u8>> {
    let mut decoder = ZlibDecoder::new(data);
    let mut out = Vec::new();
    decoder
        .read_to_end(&mut out)
        .map_err(|e| LxError::Crypto(format!("zlib inflate: {e}")))?;
    Ok(out)
}

pub fn zlib_deflate(data: &[u8]) -> LxResult<Vec<u8>> {
    let mut encoder = ZlibEncoder::new(Vec::new(), Compression::default());
    encoder
        .write_all(data)
        .map_err(|e| LxError::Crypto(format!("zlib deflate write: {e}")))?;
    encoder
        .finish()
        .map_err(|e| LxError::Crypto(format!("zlib deflate finish: {e}")))
}

/// QQ Music `zzcSign` algorithm.
pub fn tx_zzc_sign(text: &str) -> String {
    const PART_1_INDEXES: [usize; 8] = [23, 14, 6, 36, 16, 40, 7, 19];
    const PART_2_INDEXES: [usize; 8] = [16, 1, 32, 12, 19, 27, 8, 5];
    const SCRAMBLE_VALUES: [u8; 20] = [
        89, 39, 179, 150, 218, 82, 58, 252, 177, 52, 186, 123, 120, 64, 242, 133, 143, 161, 121,
        179,
    ];

    let hash = sha1_hex(text.as_bytes());
    let bytes = hash.as_bytes();

    let pick = |indexes: &[usize]| -> String {
        indexes
            .iter()
            .filter_map(|&idx| bytes.get(idx).map(|&b| b as char))
            .collect()
    };

    let part1 = pick(&PART_1_INDEXES);
    let part2 = pick(&PART_2_INDEXES);

    let mut part3 = Vec::with_capacity(20);
    for (i, &val) in SCRAMBLE_VALUES.iter().enumerate() {
        let hex_byte = u8::from_str_radix(&hash[i * 2..i * 2 + 2], 16).unwrap_or(0);
        part3.push(val ^ hex_byte);
    }

    let b64 = base64::engine::general_purpose::STANDARD
        .encode(&part3)
        .replace(['\\', '/', '+', '='], "");

    format!("zzc{part1}{b64}{part2}").to_lowercase()
}

/// NetEase Cloud Music `eapi` encryption.
pub fn wy_eapi_params(url: &str, payload: &serde_json::Value) -> LxResult<String> {
    const EAPI_KEY: &[u8] = b"e82ckenh8dichen8";
    let text = serde_json::to_string(payload)?;
    let message = format!("nobody{url}use{text}md5forencrypt");
    let digest = md5_hex(message.as_bytes());
    let data = format!("{url}-36cd479b6b5-{text}-36cd479b6b5-{digest}");
    let encrypted = aes_128_ecb_encrypt(data.as_bytes(), EAPI_KEY)?;
    Ok(hex::encode_upper(encrypted))
}

/// Migu Music search signature.
pub fn mg_signature(timestamp_ms: &str, keyword: &str) -> (String, &'static str) {
    const DEVICE_ID: &str = "963B7AA0D21511ED807EE5846EC87D20";
    const SIGNATURE_MD5: &str = "6cdc72a439cef99a3418d2a78aa28c73";
    let raw = format!(
        "{keyword}{SIGNATURE_MD5}yyapp2d16148780a1dcc7408e06336b98cfd50{DEVICE_ID}{timestamp_ms}"
    );
    (md5_hex(raw.as_bytes()), DEVICE_ID)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_zzc_sign_format() {
        let s = tx_zzc_sign(r#"{"comm":{"ct":"19"}}"#);
        assert!(s.starts_with("zzc"));
        assert!(s.len() > 20);
    }

    #[test]
    fn test_wy_eapi_encrypt() {
        let params = wy_eapi_params("/api/test", &serde_json::json!({"a": 1})).unwrap();
        assert!(!params.is_empty());
        assert!(params.chars().all(|c| c.is_ascii_hexdigit()));
    }
}
