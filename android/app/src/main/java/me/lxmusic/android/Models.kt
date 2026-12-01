package me.lxmusic.android

import kotlinx.serialization.Serializable

@Serializable
data class MusicMeta(
    val song_id: String = "",
    val album_name: String = "",
    val pic_url: String? = null,
    val hash: String? = null,
    val str_media_mid: String? = null,
    val copyright_id: String? = null,
    val lrc_url: String? = null,
    val file_path: String? = null,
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
)

@Serializable
data class LyricBundle(
    val lines: List<LyricLine> = emptyList(),
)
