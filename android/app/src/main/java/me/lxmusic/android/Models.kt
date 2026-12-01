package me.lxmusic.android

import kotlinx.serialization.Serializable

@Serializable
data class QualityOption(
    val quality: String = "128k",
    val size: String? = null,
    val hash: String? = null,
)

@Serializable
data class MusicMeta(
    val song_id: String = "",
    val album_id: String? = null,
    val album_name: String = "",
    val pic_url: String? = null,
    val qualities: List<QualityOption> = emptyList(),
    val hash: String? = null,
    val album_audio_id: String? = null,
    val str_media_mid: String? = null,
    val album_mid: String? = null,
    val copyright_id: String? = null,
    val lrc_url: String? = null,
    val file_path: String? = null,
    val ext: String? = null,
)

@Serializable
data class MusicTrack(
    val id: String,
    val name: String,
    val singer: String,
    val source: String,
    val interval: String? = null,
    val duration_secs: Int? = null,
    val meta: MusicMeta = MusicMeta(),
)

@Serializable
data class SearchResult(
    val tracks: List<MusicTrack> = emptyList(),
    val total: Int = 0,
    val page: Int = 1,
    val limit: Int = 30,
    val all_page: Int = 1,
    val source: String = "all",
)

@Serializable
data class LeaderboardBoard(
    val id: String,
    val name: String,
    val bang_id: String,
    val source: String,
)

@Serializable
data class LeaderboardDetail(
    val tracks: List<MusicTrack> = emptyList(),
    val total: Int = 0,
)

@Serializable
data class SongListTag(
    val id: String,
    val name: String,
    val category: String = "",
)

@Serializable
data class SongListSummary(
    val id: String,
    val name: String,
    val author: String = "",
    val cover_url: String? = null,
    val play_count: String? = null,
    val total: Int? = null,
    val description: String? = null,
    val source: String = "wy",
)

@Serializable
data class SongListPage(
    val lists: List<SongListSummary> = emptyList(),
    val total: Int = 0,
    val page: Int = 1,
)

@Serializable
data class SongListDetail(
    val info: SongListSummary,
    val tracks: List<MusicTrack> = emptyList(),
    val total: Int = 0,
)

@Serializable
data class Playlist(
    val id: String,
    val name: String,
    val is_system: Boolean = false,
    val track_count: Int = 0,
)

@Serializable
data class UserApiInfo(
    val id: String,
    val name: String,
    val description: String = "",
    val author: String = "",
    val version: String = "1.0.0",
    val enabled: Boolean = false,
)

@Serializable
data class ResolvedAudioUrl(
    val url: String,
    val quality: String,
    val source: String,
)

@Serializable
data class LyricLine(
    val time_ms: Long,
    val text: String,
    val translation: String? = null,
    val romaji: String? = null,
)

@Serializable
data class LyricBundle(
    val lines: List<LyricLine> = emptyList(),
)

@Serializable
data class DownloadTask(
    val id: String,
    val track: MusicTrack,
    val quality: String = "flac",
    val status: String = "Pending",
    val status_text: String = "",
    val downloaded_bytes: Long = 0,
    val total_bytes: Long = 0,
    val file_path: String = "",
    val created_at: Long = 0,
)

@Serializable
data class AppSettings(
    val preferred_quality: String = "flac",
    val auto_switch_source: Boolean = true,
    val download_dir: String = "",
    val file_name_template: String = "{singer} - {name}",
    val write_metadata_tags: Boolean = true,
    val embed_lyric_in_file: Boolean = true,
    val max_concurrent_downloads: Int = 3,
    val proxy_url: String? = null,
    val active_user_api_id: String? = null,
    val sync_server_url: String? = null,
    val sync_auth_code: String? = null,
    val theme_id: String = "emerald",
    val desktop_lyric_enabled: Boolean = false,
    val desktop_lyric_locked: Boolean = false,
    val desktop_lyric_font_size: Float = 24f,
    val show_translation: Boolean = true,
    val show_romaji: Boolean = false,
    val extra: Map<String, String> = emptyMap(),
)

@Serializable
data class BackupRestoreSummary(
    val playlists_restored: Int = 0,
    val tracks_restored: Int = 0,
    val user_apis_restored: Int = 0,
    val dislikes_restored: Int = 0,
    val settings_restored: Boolean = false,
)

enum class PlayMode(val label: String) {
    LIST_LOOP("列表循环"),
    SHUFFLE("随机播放"),
    SINGLE_LOOP("单曲循环"),
}

val MUSIC_SOURCES = listOf(
    "wy" to "网易云",
    "tx" to "QQ音乐",
    "kw" to "酷我",
    "kg" to "酷狗",
    "mg" to "咪咕",
)

val SEARCH_SOURCES = listOf("all" to "聚合") + MUSIC_SOURCES

fun sourceLabel(source: String): String = when (source.lowercase()) {
    "wy" -> "网易"
    "tx" -> "QQ"
    "kw" -> "酷我"
    "kg" -> "酷狗"
    "mg" -> "咪咕"
    "local" -> "本地"
    else -> source.uppercase()
}

fun formatTimeMs(ms: Long): String {
    val totalSec = (ms / 1000L).coerceAtLeast(0L)
    val min = totalSec / 60L
    val sec = totalSec % 60L
    return "%02d:%02d".format(min, sec)
}
