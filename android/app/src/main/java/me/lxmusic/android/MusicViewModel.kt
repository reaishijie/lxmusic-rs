package me.lxmusic.android

import android.app.Application
import android.content.ComponentName
import androidx.core.content.ContextCompat
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Player
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import uniffi.lx_ffi.LxEngineHandle

class MusicViewModel(application: Application) : AndroidViewModel(application) {
    private val json = Json { ignoreUnknownKeys = true }
    private val engine = LxEngineHandle(application.filesDir.resolve("lx_music_me").absolutePath)
    private var controller: MediaController? = null

    private val _searchTracks = MutableStateFlow<List<MusicTrack>>(emptyList())
    val searchTracks = _searchTracks.asStateFlow()

    private val _boardTracks = MutableStateFlow<List<MusicTrack>>(emptyList())
    val boardTracks = _boardTracks.asStateFlow()

    private val _playlists = MutableStateFlow<List<Playlist>>(emptyList())
    val playlists = _playlists.asStateFlow()

    private val _playlistTracks = MutableStateFlow<List<MusicTrack>>(emptyList())
    val playlistTracks = _playlistTracks.asStateFlow()

    private val _userApis = MutableStateFlow<List<UserApiInfo>>(emptyList())
    val userApis = _userApis.asStateFlow()

    private val _currentTrack = MutableStateFlow<MusicTrack?>(null)
    val currentTrack = _currentTrack.asStateFlow()

    private val _isPlaying = MutableStateFlow(false)
    val isPlaying = _isPlaying.asStateFlow()

    private val _currentLyric = MutableStateFlow("")
    val currentLyric = _currentLyric.asStateFlow()

    private val _toast = MutableStateFlow<String?>(null)
    val toast = _toast.asStateFlow()

    private var lyricLines: List<LyricLine> = emptyList()
    private var queue: List<MusicTrack> = emptyList()
    private var queueIndex: Int = -1

    init {
        connectMediaController(application)
        viewModelScope.launch {
            withContext(Dispatchers.IO) {
                runCatching { engine.initActiveUserApi() }
            }
            reloadPlaylists()
            reloadUserApis()
            loadLeaderboard("wy")
        }
        startLyricTicker()
    }

    private fun connectMediaController(app: Application) {
        val token = SessionToken(app, ComponentName(app, PlaybackService::class.java))
        val future = MediaController.Builder(app, token).buildAsync()
        future.addListener({
            controller = runCatching { future.get() }.getOrNull()
            controller?.addListener(object : Player.Listener {
                override fun onIsPlayingChanged(playing: Boolean) {
                    _isPlaying.value = playing
                }

                override fun onPlaybackStateChanged(state: Int) {
                    if (state == Player.STATE_ENDED) {
                        playNext()
                    }
                }
            })
        }, ContextCompat.getMainExecutor(app))
    }

    private fun startLyricTicker() {
        viewModelScope.launch {
            while (true) {
                val pos = controller?.currentPosition ?: 0L
                if (lyricLines.isNotEmpty()) {
                    val active = lyricLines.lastOrNull { it.time_ms <= pos }
                    _currentLyric.value = active?.text ?: ""
                }
                delay(200)
            }
        }
    }

    fun showToast(msg: String) {
        _toast.value = msg
        viewModelScope.launch {
            delay(2500)
            if (_toast.value == msg) _toast.value = null
        }
    }

    fun search(source: String, keyword: String) {
        val kw = keyword.trim()
        if (kw.isEmpty()) return
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) {
                    engine.search(source, kw, 1u, 30u)
                }
                json.decodeFromString<SearchResult>(raw).tracks
            }.onSuccess {
                _searchTracks.value = it
            }.onFailure {
                showToast("搜索失败: ${it.message}")
            }
        }
    }

    fun loadLeaderboard(source: String) {
        viewModelScope.launch {
            runCatching {
                val boardsRaw = withContext(Dispatchers.IO) { engine.leaderboardBoards(source) }
                val boards = json.decodeFromString<List<LeaderboardBoard>>(boardsRaw)
                val first = boards.firstOrNull() ?: return@runCatching emptyList()
                val detailRaw = withContext(Dispatchers.IO) {
                    engine.leaderboardDetail(source, first.bang_id, 1u, 60u)
                }
                json.decodeFromString<LeaderboardDetail>(detailRaw).tracks
            }.onSuccess {
                _boardTracks.value = it
            }
        }
    }

    fun reloadPlaylists() {
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.listPlaylists() }
                json.decodeFromString<List<Playlist>>(raw)
            }.onSuccess { list ->
                _playlists.value = list
                list.firstOrNull()?.let { loadPlaylistTracks(it.id) }
            }
        }
    }

    fun loadPlaylistTracks(playlistId: String) {
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.getPlaylistTracks(playlistId) }
                json.decodeFromString<List<MusicTrack>>(raw)
            }.onSuccess { _playlistTracks.value = it }
        }
    }

    fun reloadUserApis() {
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.listUserApis() }
                json.decodeFromString<List<UserApiInfo>>(raw)
            }.onSuccess { _userApis.value = it }
        }
    }

    fun importUserApiScript(script: String) {
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.importUserApiScript(script) }
                json.decodeFromString<UserApiInfo>(raw)
            }.onSuccess {
                reloadUserApis()
                showToast("已导入并启用音源「${it.name}」")
            }.onFailure {
                showToast("导入音源失败: ${it.message}")
            }
        }
    }

    fun activateUserApi(id: String) {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.activateUserApi(id) }
            }.onSuccess {
                reloadUserApis()
                showToast("已切换自定义音源")
            }
        }
    }

    fun playTrack(track: MusicTrack, inQueue: List<MusicTrack>? = null) {
        if (inQueue != null) {
            queue = inQueue
            queueIndex = inQueue.indexOfFirst { it.id == track.id }.coerceAtLeast(0)
        }
        _currentTrack.value = track
        _currentLyric.value = "${track.name} - ${track.singer}"
        lyricLines = emptyList()

        viewModelScope.launch {
            val trackJson = json.encodeToString(track)
            // Fetch lyrics concurrently
            launch(Dispatchers.IO) {
                runCatching {
                    val raw = engine.getLyric(trackJson)
                    lyricLines = json.decodeFromString<LyricBundle>(raw).lines
                }
            }

            runCatching {
                val raw = withContext(Dispatchers.IO) {
                    engine.resolveAudioUrl(trackJson, null)
                }
                json.decodeFromString<ResolvedAudioUrl>(raw)
            }.onSuccess { resolved ->
                val mediaItem = MediaItem.Builder()
                    .setUri(resolved.url)
                    .setMediaMetadata(
                        MediaMetadata.Builder()
                            .setTitle(track.name)
                            .setArtist(track.singer)
                            .setAlbumTitle(track.meta.album_name)
                            .build()
                    )
                    .build()
                controller?.apply {
                    setMediaItem(mediaItem)
                    prepare()
                    play()
                }
                withContext(Dispatchers.IO) { runCatching { engine.recordPlay(trackJson) } }
            }.onFailure {
                showToast(it.message ?: "播放失败，请先导入自定义音源")
            }
        }
    }

    fun togglePlayPause() {
        val c = controller ?: return
        if (c.isPlaying) c.pause() else c.play()
    }

    fun playNext() {
        if (queue.isEmpty()) return
        queueIndex = (queueIndex + 1) % queue.size
        playTrack(queue[queueIndex])
    }

    fun playPrevious() {
        if (queue.isEmpty()) return
        queueIndex = (queueIndex - 1 + queue.size) % queue.size
        playTrack(queue[queueIndex])
    }

    fun backupWebDav(url: String, user: String, pass: String) {
        viewModelScope.launch {
            val payload = """{"provider":"web_dav","url":${json.encodeToString(url)},"username":${json.encodeToString(user)},"password":${json.encodeToString(pass)}}"""
            runCatching {
                withContext(Dispatchers.IO) { engine.backupToTarget(payload) }
            }.onSuccess { showToast(it) }
                .onFailure { showToast("备份失败: ${it.message}") }
        }
    }

    fun restoreWebDav(url: String, user: String, pass: String) {
        viewModelScope.launch {
            val payload = """{"provider":"web_dav","url":${json.encodeToString(url)},"username":${json.encodeToString(user)},"password":${json.encodeToString(pass)}}"""
            runCatching {
                withContext(Dispatchers.IO) { engine.restoreFromTarget(payload) }
            }.onSuccess {
                reloadPlaylists()
                reloadUserApis()
                showToast("已从 WebDAV 恢复全量备份")
            }.onFailure { showToast("恢复失败: ${it.message}") }
        }
    }
}
