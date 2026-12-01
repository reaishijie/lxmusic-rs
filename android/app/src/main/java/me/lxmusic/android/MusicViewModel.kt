package me.lxmusic.android

import android.app.Application
import android.content.ComponentName
import android.net.Uri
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
import java.io.File
import kotlin.random.Random

class MusicViewModel(application: Application) : AndroidViewModel(application) {
    private val json = Json {
        ignoreUnknownKeys = true
        encodeDefaults = true
    }
    private val dataDir = application.filesDir.resolve("lx_music_me").apply { mkdirs() }
    private val engine = LxEngineHandle(dataDir.absolutePath)
    private var controller: MediaController? = null

    // ==================== Playback State ====================
    private val _currentTrack = MutableStateFlow<MusicTrack?>(null)
    val currentTrack = _currentTrack.asStateFlow()

    private val _currentArtwork = MutableStateFlow<String?>(null)
    val currentArtwork = _currentArtwork.asStateFlow()

    private val _currentQuality = MutableStateFlow<String?>(null)
    val currentQuality = _currentQuality.asStateFlow()

    private val _isPlaying = MutableStateFlow(false)
    val isPlaying = _isPlaying.asStateFlow()

    private val _isBuffering = MutableStateFlow(false)
    val isBuffering = _isBuffering.asStateFlow()

    private val _positionMs = MutableStateFlow(0L)
    val positionMs = _positionMs.asStateFlow()

    private val _durationMs = MutableStateFlow(0L)
    val durationMs = _durationMs.asStateFlow()

    private val _playMode = MutableStateFlow(PlayMode.LIST_LOOP)
    val playMode = _playMode.asStateFlow()

    private val _queue = MutableStateFlow<List<MusicTrack>>(emptyList())
    val queue = _queue.asStateFlow()

    private val _queueIndex = MutableStateFlow(-1)
    val queueIndex = _queueIndex.asStateFlow()

    private val _lyricLines = MutableStateFlow<List<LyricLine>>(emptyList())
    val lyricLines = _lyricLines.asStateFlow()

    private val _activeLyricIndex = MutableStateFlow(-1)
    val activeLyricIndex = _activeLyricIndex.asStateFlow()

    private val _currentLyric = MutableStateFlow("")
    val currentLyric = _currentLyric.asStateFlow()

    private val _lyricOffsetMs = MutableStateFlow(0L)
    val lyricOffsetMs = _lyricOffsetMs.asStateFlow()

    private val _lovedIds = MutableStateFlow<Set<String>>(emptySet())
    val lovedIds = _lovedIds.asStateFlow()

    // ==================== Search State ====================
    private val _searchSource = MutableStateFlow("all")
    val searchSource = _searchSource.asStateFlow()

    private val _searchTracks = MutableStateFlow<List<MusicTrack>>(emptyList())
    val searchTracks = _searchTracks.asStateFlow()

    private val _searchLoading = MutableStateFlow(false)
    val searchLoading = _searchLoading.asStateFlow()

    private val _hotSearch = MutableStateFlow<List<String>>(emptyList())
    val hotSearch = _hotSearch.asStateFlow()

    private val _searchHistory = MutableStateFlow<List<String>>(emptyList())
    val searchHistory = _searchHistory.asStateFlow()

    // ==================== Leaderboard State ====================
    private val _leaderboardSource = MutableStateFlow("wy")
    val leaderboardSource = _leaderboardSource.asStateFlow()

    private val _leaderboardBoards = MutableStateFlow<List<LeaderboardBoard>>(emptyList())
    val leaderboardBoards = _leaderboardBoards.asStateFlow()

    private val _selectedBoardId = MutableStateFlow<String?>(null)
    val selectedBoardId = _selectedBoardId.asStateFlow()

    private val _boardTracks = MutableStateFlow<List<MusicTrack>>(emptyList())
    val boardTracks = _boardTracks.asStateFlow()

    private val _boardLoading = MutableStateFlow(false)
    val boardLoading = _boardLoading.asStateFlow()

    // ==================== Song List (Discover) State ====================
    private val _songListSource = MutableStateFlow("wy")
    val songListSource = _songListSource.asStateFlow()

    private val _songListTags = MutableStateFlow<List<SongListTag>>(emptyList())
    val songListTags = _songListTags.asStateFlow()

    private val _selectedTagId = MutableStateFlow("")
    val selectedTagId = _selectedTagId.asStateFlow()

    private val _songLists = MutableStateFlow<List<SongListSummary>>(emptyList())
    val songLists = _songLists.asStateFlow()

    private val _songListLoading = MutableStateFlow(false)
    val songListLoading = _songListLoading.asStateFlow()

    private val _openedSongList = MutableStateFlow<SongListSummary?>(null)
    val openedSongList = _openedSongList.asStateFlow()

    private val _openedSongListTracks = MutableStateFlow<List<MusicTrack>>(emptyList())
    val openedSongListTracks = _openedSongListTracks.asStateFlow()

    private val _openedSongListLoading = MutableStateFlow(false)
    val openedSongListLoading = _openedSongListLoading.asStateFlow()

    // ==================== Library State ====================
    private val _playlists = MutableStateFlow<List<Playlist>>(emptyList())
    val playlists = _playlists.asStateFlow()

    private val _selectedPlaylistId = MutableStateFlow("love")
    val selectedPlaylistId = _selectedPlaylistId.asStateFlow()

    private val _playlistTracks = MutableStateFlow<List<MusicTrack>>(emptyList())
    val playlistTracks = _playlistTracks.asStateFlow()

    private val _playHistory = MutableStateFlow<List<MusicTrack>>(emptyList())
    val playHistory = _playHistory.asStateFlow()

    private val _downloads = MutableStateFlow<List<DownloadTask>>(emptyList())
    val downloads = _downloads.asStateFlow()

    // ==================== Settings & User APIs ====================
    private val _settings = MutableStateFlow(AppSettings())
    val settings = _settings.asStateFlow()

    private val _userApis = MutableStateFlow<List<UserApiInfo>>(emptyList())
    val userApis = _userApis.asStateFlow()

    private val _toast = MutableStateFlow<String?>(null)
    val toast = _toast.asStateFlow()

    init {
        connectMediaController(application)
        viewModelScope.launch {
            loadSettings()
            withContext(Dispatchers.IO) {
                runCatching { engine.initActiveUserApi() }
            }
            reloadUserApis()
            reloadPlaylists()
            loadPlayHistory()
            reloadDownloads()
            loadSearchHistory()
            loadHotSearch("wy")
            selectLeaderboardSource("wy")
            selectSongListSource("wy")
        }
        startProgressAndLyricTicker()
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
                    _isBuffering.value = state == Player.STATE_BUFFERING
                    if (state == Player.STATE_READY) {
                        val dur = controller?.duration ?: 0L
                        if (dur > 0) _durationMs.value = dur
                    } else if (state == Player.STATE_ENDED) {
                        onTrackEnded()
                    }
                }
            })
        }, ContextCompat.getMainExecutor(app))
    }

    private fun startProgressAndLyricTicker() {
        viewModelScope.launch {
            while (true) {
                val c = controller
                if (c != null) {
                    val pos = c.currentPosition.coerceAtLeast(0L)
                    val dur = c.duration.coerceAtLeast(0L)
                    _positionMs.value = pos
                    if (dur > 0L) _durationMs.value = dur

                    val lines = _lyricLines.value
                    if (lines.isNotEmpty()) {
                        val effectivePos = (pos + _lyricOffsetMs.value).coerceAtLeast(0L)
                        var idx = -1
                        for (i in lines.indices) {
                            if (lines[i].time_ms <= effectivePos) idx = i else break
                        }
                        if (idx != _activeLyricIndex.value) {
                            _activeLyricIndex.value = idx
                            _currentLyric.value = if (idx >= 0) lines[idx].text else ""
                        }
                    }
                }
                delay(200)
            }
        }
    }

    fun showToast(msg: String) {
        _toast.value = msg
        viewModelScope.launch {
            delay(2600)
            if (_toast.value == msg) _toast.value = null
        }
    }

    // ==================== Search ====================

    fun setSearchSource(source: String) {
        _searchSource.value = source
        val hotSrc = if (source == "all") "wy" else source
        loadHotSearch(hotSrc)
    }

    fun loadHotSearch(source: String) {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.hotSearch(source) }
            }.onSuccess { _hotSearch.value = it }
        }
    }

    fun loadSearchHistory() {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.searchHistory(16u) }
            }.onSuccess { _searchHistory.value = it }
        }
    }

    fun clearSearchHistory() {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.clearSearchHistory() }
            }.onSuccess { _searchHistory.value = emptyList() }
        }
    }

    fun search(keyword: String, source: String = _searchSource.value) {
        val kw = keyword.trim()
        if (kw.isEmpty()) return
        _searchSource.value = source
        _searchLoading.value = true
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) {
                    engine.search(source, kw, 1u, 30u)
                }
                json.decodeFromString<SearchResult>(raw).tracks
            }.onSuccess {
                _searchTracks.value = it
                loadSearchHistory()
            }.onFailure {
                showToast("搜索失败: ${it.message}")
            }
            _searchLoading.value = false
        }
    }

    // ==================== Leaderboards ====================

    fun selectLeaderboardSource(source: String) {
        _leaderboardSource.value = source
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.leaderboardBoards(source) }
                json.decodeFromString<List<LeaderboardBoard>>(raw)
            }.onSuccess { boards ->
                _leaderboardBoards.value = boards
                val first = boards.firstOrNull()
                if (first != null) {
                    selectLeaderboardBoard(first)
                } else {
                    _selectedBoardId.value = null
                    _boardTracks.value = emptyList()
                }
            }
        }
    }

    fun selectLeaderboardBoard(board: LeaderboardBoard) {
        _selectedBoardId.value = board.id
        _boardLoading.value = true
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) {
                    engine.leaderboardDetail(board.source, board.bang_id, 1u, 60u)
                }
                json.decodeFromString<LeaderboardDetail>(raw).tracks
            }.onSuccess {
                _boardTracks.value = it
            }.onFailure {
                showToast("加载榜单失败: ${it.message}")
            }
            _boardLoading.value = false
        }
    }

    // ==================== Song Lists (Discover) ====================

    fun selectSongListSource(source: String) {
        _songListSource.value = source
        _selectedTagId.value = ""
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.songListTags(source) }
                json.decodeFromString<List<SongListTag>>(raw)
            }.onSuccess { _songListTags.value = it }
            loadSongLists(source, "")
        }
    }

    fun loadSongLists(source: String = _songListSource.value, tagId: String = _selectedTagId.value) {
        _selectedTagId.value = tagId
        _songListLoading.value = true
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) {
                    engine.songListPage(source, tagId, "hot", 1u, 30u)
                }
                json.decodeFromString<SongListPage>(raw).lists
            }.onSuccess {
                _songLists.value = it
            }.onFailure {
                showToast("加载歌单广场失败: ${it.message}")
            }
            _songListLoading.value = false
        }
    }

    fun openSongList(summary: SongListSummary) {
        _openedSongList.value = summary
        _openedSongListTracks.value = emptyList()
        _openedSongListLoading.value = true
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) {
                    engine.songListDetail(summary.source, summary.id, 1u, 100u)
                }
                json.decodeFromString<SongListDetail>(raw).tracks
            }.onSuccess {
                _openedSongListTracks.value = it
            }.onFailure {
                showToast("加载歌单详情失败: ${it.message}")
            }
            _openedSongListLoading.value = false
        }
    }

    fun closeSongList() {
        _openedSongList.value = null
        _openedSongListTracks.value = emptyList()
    }

    fun saveOpenedSongListAsLocal() {
        val info = _openedSongList.value ?: return
        val tracks = _openedSongListTracks.value
        if (tracks.isEmpty()) return
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) {
                    val createdRaw = engine.createPlaylist(info.name)
                    val pl = json.decodeFromString<Playlist>(createdRaw)
                    engine.addTracksToPlaylist(pl.id, json.encodeToString(tracks), false)
                }
            }.onSuccess {
                reloadPlaylists()
                showToast("已收藏歌单「${info.name}」(${tracks.size} 首)")
            }.onFailure {
                showToast("收藏歌单失败: ${it.message}")
            }
        }
    }

    // ==================== Playlists & Library ====================

    fun reloadPlaylists() {
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.listPlaylists() }
                json.decodeFromString<List<Playlist>>(raw)
            }.onSuccess { list ->
                _playlists.value = list
                val targetId = if (list.any { it.id == _selectedPlaylistId.value }) {
                    _selectedPlaylistId.value
                } else {
                    list.firstOrNull()?.id ?: "love"
                }
                selectPlaylist(targetId)
                refreshLovedSet()
            }
        }
    }

    private fun refreshLovedSet() {
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.getPlaylistTracks("love") }
                json.decodeFromString<List<MusicTrack>>(raw).map { it.id }.toSet()
            }.onSuccess { _lovedIds.value = it }
        }
    }

    fun selectPlaylist(playlistId: String) {
        _selectedPlaylistId.value = playlistId
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.getPlaylistTracks(playlistId) }
                json.decodeFromString<List<MusicTrack>>(raw)
            }.onSuccess { _playlistTracks.value = it }
        }
    }

    fun createPlaylist(name: String) {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.createPlaylist(trimmed) }
            }.onSuccess {
                reloadPlaylists()
                showToast("已创建歌单「$trimmed」")
            }.onFailure { showToast("创建失败: ${it.message}") }
        }
    }

    fun importOnlinePlaylist(sourceHint: String?, linkOrId: String, onDone: (Boolean) -> Unit = {}) {
        val trimmed = linkOrId.trim()
        if (trimmed.isEmpty()) {
            showToast("请输入歌单链接或 ID")
            onDone(false)
            return
        }
        val hint = sourceHint?.takeIf { it.isNotBlank() && it != "auto" }
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) {
                    engine.importOnlinePlaylist(hint, trimmed)
                }
                json.decodeFromString<Playlist>(raw)
            }.onSuccess { pl ->
                reloadPlaylists()
                selectPlaylist(pl.id)
                showToast("已导入歌单「${pl.name}」(${pl.track_count} 首)")
                onDone(true)
            }.onFailure {
                showToast("导入歌单失败: ${it.message}")
                onDone(false)
            }
        }
    }

    fun renamePlaylist(id: String, newName: String) {
        val trimmed = newName.trim()
        if (trimmed.isEmpty()) return
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.renamePlaylist(id, trimmed) }
            }.onSuccess {
                reloadPlaylists()
                showToast("已重命名为「$trimmed」")
            }.onFailure { showToast("重命名失败: ${it.message}") }
        }
    }

    fun deletePlaylist(id: String) {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.deletePlaylist(id) }
            }.onSuccess {
                reloadPlaylists()
                showToast("已删除歌单")
            }.onFailure { showToast("删除失败: ${it.message}") }
        }
    }

    fun addTrackToPlaylist(playlistId: String, track: MusicTrack, playlistName: String? = null) {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) {
                    engine.addTracksToPlaylist(playlistId, json.encodeToString(listOf(track)), false)
                }
            }.onSuccess {
                reloadPlaylists()
                showToast("已添加到「${playlistName ?: "歌单"}」")
            }.onFailure { showToast("添加失败: ${it.message}") }
        }
    }

    fun removeTrackFromPlaylist(playlistId: String, trackId: String) {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) {
                    engine.removeTracksFromPlaylist(playlistId, listOf(trackId))
                }
            }.onSuccess {
                reloadPlaylists()
                showToast("已从歌单移除")
            }
        }
    }

    fun toggleLove(track: MusicTrack) {
        viewModelScope.launch {
            runCatching {
                val trackJson = json.encodeToString(track)
                withContext(Dispatchers.IO) { engine.toggleLove(trackJson) }
            }.onSuccess { loved ->
                refreshLovedSet()
                reloadPlaylists()
                showToast(if (loved) "已添加到「我的收藏」" else "已取消收藏")
            }
        }
    }

    fun loadPlayHistory() {
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.playHistory(100u) }
                json.decodeFromString<List<MusicTrack>>(raw)
            }.onSuccess { _playHistory.value = it }
        }
    }

    // ==================== Downloads ====================

    fun startDownload(track: MusicTrack, quality: String? = null) {
        viewModelScope.launch {
            runCatching {
                val trackJson = json.encodeToString(track)
                withContext(Dispatchers.IO) { engine.startDownload(trackJson, quality) }
            }.onSuccess {
                reloadDownloads()
                showToast("已开始下载「${track.name}」")
            }.onFailure {
                showToast("下载失败: ${it.message}")
            }
        }
    }

    fun reloadDownloads() {
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.listDownloads() }
                json.decodeFromString<List<DownloadTask>>(raw)
            }.onSuccess { _downloads.value = it }
        }
    }

    fun deleteDownload(id: String) {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.deleteDownload(id) }
            }.onSuccess {
                reloadDownloads()
                showToast("已删除下载任务")
            }
        }
    }

    // ==================== Playback Control ====================

    fun playTrack(track: MusicTrack, inQueue: List<MusicTrack>? = null) {
        if (inQueue != null && inQueue.isNotEmpty()) {
            _queue.value = inQueue
            _queueIndex.value = inQueue.indexOfFirst { it.id == track.id }.coerceAtLeast(0)
        } else if (_queue.value.none { it.id == track.id }) {
            val updated = _queue.value + track
            _queue.value = updated
            _queueIndex.value = updated.lastIndex
        } else {
            _queueIndex.value = _queue.value.indexOfFirst { it.id == track.id }.coerceAtLeast(0)
        }

        _currentTrack.value = track
        _currentArtwork.value = track.meta.pic_url?.takeIf { it.isNotBlank() }
        _currentQuality.value = null
        _currentLyric.value = "${track.name} - ${track.singer}"
        _lyricLines.value = emptyList()
        _activeLyricIndex.value = -1
        _lyricOffsetMs.value = 0L
        _positionMs.value = 0L
        _durationMs.value = (track.duration_secs ?: 0) * 1000L
        _isBuffering.value = true

        viewModelScope.launch {
            val trackJson = json.encodeToString(track)

            // Fetch artwork if missing
            if (track.meta.pic_url.isNullOrBlank()) {
                launch(Dispatchers.IO) {
                    runCatching { engine.getPic(trackJson) }.onSuccess { url ->
                        if (url.isNotBlank() && _currentTrack.value?.id == track.id) {
                            _currentArtwork.value = url
                        }
                    }
                }
            }

            // Fetch lyrics concurrently
            launch(Dispatchers.IO) {
                runCatching {
                    val raw = engine.getLyric(trackJson)
                    json.decodeFromString<LyricBundle>(raw).lines
                }.onSuccess { lines ->
                    if (_currentTrack.value?.id == track.id) {
                        _lyricLines.value = lines
                    }
                }
            }

            runCatching {
                val raw = withContext(Dispatchers.IO) {
                    engine.resolveAudioUrl(trackJson, _settings.value.preferred_quality)
                }
                json.decodeFromString<ResolvedAudioUrl>(raw)
            }.onSuccess { resolved ->
                if (_currentTrack.value?.id != track.id) return@onSuccess
                _currentQuality.value = resolved.quality
                val artUri = _currentArtwork.value?.takeIf { it.isNotBlank() }?.let { Uri.parse(it) }
                val mediaUri = if (resolved.url.startsWith("file://")) {
                    Uri.fromFile(File(resolved.url.removePrefix("file://")))
                } else {
                    Uri.parse(resolved.url)
                }
                val mediaItem = MediaItem.Builder()
                    .setUri(mediaUri)
                    .setMediaMetadata(
                        MediaMetadata.Builder()
                            .setTitle(track.name)
                            .setArtist(track.singer)
                            .setAlbumTitle(track.meta.album_name)
                            .apply { if (artUri != null) setArtworkUri(artUri) }
                            .build()
                    )
                    .build()
                controller?.apply {
                    setMediaItem(mediaItem)
                    prepare()
                    play()
                }
                withContext(Dispatchers.IO) { runCatching { engine.recordPlay(trackJson) } }
                loadPlayHistory()
            }.onFailure {
                _isBuffering.value = false
                showToast(it.message ?: "播放失败，请先在设置中导入自定义音源")
            }
        }
    }

    fun playAll(tracks: List<MusicTrack>) {
        if (tracks.isEmpty()) return
        playTrack(tracks.first(), tracks)
    }

    fun playNextInQueue(track: MusicTrack) {
        val current = _queue.value.toMutableList()
        val idx = _queueIndex.value
        if (current.isEmpty() || idx < 0) {
            playTrack(track, listOf(track))
            return
        }
        val insertPos = (idx + 1).coerceAtMost(current.size)
        current.add(insertPos, track)
        _queue.value = current
        showToast("已加入下一首播放")
    }

    fun removeFromQueue(index: Int) {
        val current = _queue.value.toMutableList()
        if (index !in current.indices) return
        current.removeAt(index)
        _queue.value = current
        if (index < _queueIndex.value) {
            _queueIndex.value = (_queueIndex.value - 1).coerceAtLeast(0)
        } else if (index == _queueIndex.value && current.isNotEmpty()) {
            val nextIdx = index.coerceAtMost(current.lastIndex)
            playTrack(current[nextIdx])
        }
    }

    fun clearQueue() {
        controller?.stop()
        _queue.value = emptyList()
        _queueIndex.value = -1
        _currentTrack.value = null
        _isPlaying.value = false
    }

    fun togglePlayPause() {
        val c = controller ?: return
        if (c.isPlaying) c.pause() else c.play()
    }

    fun seekTo(ms: Long) {
        controller?.seekTo(ms.coerceAtLeast(0L))
        _positionMs.value = ms.coerceAtLeast(0L)
    }

    fun adjustLyricOffset(deltaMs: Long) {
        _lyricOffsetMs.value = (_lyricOffsetMs.value + deltaMs).coerceIn(-30_000L, 30_000L)
    }

    fun resetLyricOffset() {
        _lyricOffsetMs.value = 0L
    }

    fun cyclePlayMode() {
        val modes = PlayMode.entries
        val next = modes[(modes.indexOf(_playMode.value) + 1) % modes.size]
        _playMode.value = next
        showToast("播放模式：${next.label}")
    }

    private fun onTrackEnded() {
        val list = _queue.value
        if (list.isEmpty()) return
        when (_playMode.value) {
            PlayMode.SINGLE_LOOP -> {
                controller?.seekTo(0L)
                controller?.play()
            }
            PlayMode.SHUFFLE -> {
                val nextIdx = if (list.size > 1) {
                    var r = Random.nextInt(list.size)
                    while (r == _queueIndex.value) r = Random.nextInt(list.size)
                    r
                } else 0
                _queueIndex.value = nextIdx
                playTrack(list[nextIdx])
            }
            PlayMode.LIST_LOOP -> playNext()
        }
    }

    fun playNext() {
        val list = _queue.value
        if (list.isEmpty()) return
        val nextIdx = if (_playMode.value == PlayMode.SHUFFLE && list.size > 1) {
            var r = Random.nextInt(list.size)
            while (r == _queueIndex.value) r = Random.nextInt(list.size)
            r
        } else {
            (_queueIndex.value + 1) % list.size
        }
        _queueIndex.value = nextIdx
        playTrack(list[nextIdx])
    }

    fun playPrevious() {
        val list = _queue.value
        if (list.isEmpty()) return
        val prevIdx = (_queueIndex.value - 1 + list.size) % list.size
        _queueIndex.value = prevIdx
        playTrack(list[prevIdx])
    }

    // ==================== Settings, User APIs & Backup ====================

    private suspend fun loadSettings() {
        runCatching {
            val raw = withContext(Dispatchers.IO) { engine.getSettings() }
            json.decodeFromString<AppSettings>(raw)
        }.onSuccess { _settings.value = it }
    }

    fun updateSettings(transform: (AppSettings) -> AppSettings) {
        val updated = transform(_settings.value)
        _settings.value = updated
        viewModelScope.launch {
            runCatching {
                val raw = json.encodeToString(updated)
                withContext(Dispatchers.IO) { engine.updateSettings(raw) }
            }.onFailure { showToast("保存设置失败: ${it.message}") }
        }
    }

    fun clearCaches() {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.clearCaches() }
            }.onSuccess { showToast("已清理音频与歌词缓存") }
                .onFailure { showToast("清理失败: ${it.message}") }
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

    fun importUserApiFromUrl(url: String) {
        val trimmed = url.trim()
        if (trimmed.isEmpty()) return
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.importUserApiFromUrl(trimmed) }
                json.decodeFromString<UserApiInfo>(raw)
            }.onSuccess {
                reloadUserApis()
                showToast("已从链接导入音源「${it.name}」")
            }.onFailure {
                showToast("链接导入失败: ${it.message}")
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
            }.onFailure { showToast("切换失败: ${it.message}") }
        }
    }

    fun deleteUserApi(id: String) {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.deleteUserApi(id) }
            }.onSuccess {
                reloadUserApis()
                showToast("已删除自定义音源")
            }.onFailure { showToast("删除失败: ${it.message}") }
        }
    }

    fun backupToTarget(payloadJson: String) {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.backupToTarget(payloadJson) }
            }.onSuccess { showToast(it) }
                .onFailure { showToast("备份失败: ${it.message}") }
        }
    }

    fun restoreFromTarget(payloadJson: String) {
        viewModelScope.launch {
            runCatching {
                val raw = withContext(Dispatchers.IO) { engine.restoreFromTarget(payloadJson) }
                json.decodeFromString<BackupRestoreSummary>(raw)
            }.onSuccess { s ->
                loadSettings()
                reloadPlaylists()
                reloadUserApis()
                loadPlayHistory()
                showToast("已恢复 ${s.playlists_restored} 个歌单、${s.tracks_restored} 首歌曲、${s.user_apis_restored} 个音源")
            }.onFailure { showToast("恢复失败: ${it.message}") }
        }
    }

    fun backupWebDav(url: String, user: String, pass: String) {
        val payload = """{"provider":"web_dav","url":${json.encodeToString(url.trim())},"username":${json.encodeToString(user.trim())},"password":${json.encodeToString(pass)}}"""
        backupToTarget(payload)
    }

    fun restoreWebDav(url: String, user: String, pass: String) {
        val payload = """{"provider":"web_dav","url":${json.encodeToString(url.trim())},"username":${json.encodeToString(user.trim())},"password":${json.encodeToString(pass)}}"""
        restoreFromTarget(payload)
    }

    fun backupS3(endpoint: String, region: String, bucket: String, key: String, accessKey: String, secretKey: String) {
        val payload = """{"provider":"s3","endpoint":${json.encodeToString(endpoint.trim())},"region":${json.encodeToString(region.trim())},"bucket":${json.encodeToString(bucket.trim())},"object_key":${json.encodeToString(key.trim())},"access_key":${json.encodeToString(accessKey.trim())},"secret_key":${json.encodeToString(secretKey)},"path_style":true}"""
        backupToTarget(payload)
    }

    fun restoreS3(endpoint: String, region: String, bucket: String, key: String, accessKey: String, secretKey: String) {
        val payload = """{"provider":"s3","endpoint":${json.encodeToString(endpoint.trim())},"region":${json.encodeToString(region.trim())},"bucket":${json.encodeToString(bucket.trim())},"object_key":${json.encodeToString(key.trim())},"access_key":${json.encodeToString(accessKey.trim())},"secret_key":${json.encodeToString(secretKey)},"path_style":true}"""
        restoreFromTarget(payload)
    }

    fun backupLocalFile(onContentReady: (String) -> Unit) {
        viewModelScope.launch {
            runCatching {
                val tmp = File(dataDir, "export_backup_tmp.json")
                val payload = """{"provider":"local","file_path":${json.encodeToString(tmp.absolutePath)}}"""
                withContext(Dispatchers.IO) {
                    engine.backupToTarget(payload)
                    tmp.readText()
                }
            }.onSuccess { text ->
                onContentReady(text)
            }.onFailure { showToast("导出备份失败: ${it.message}") }
        }
    }

    fun restoreLocalFileContent(content: String) {
        viewModelScope.launch {
            runCatching {
                val tmp = File(dataDir, "import_backup_tmp.json")
                withContext(Dispatchers.IO) { tmp.writeText(content) }
                val payload = """{"provider":"local","file_path":${json.encodeToString(tmp.absolutePath)}}"""
                val raw = withContext(Dispatchers.IO) { engine.restoreFromTarget(payload) }
                json.decodeFromString<BackupRestoreSummary>(raw)
            }.onSuccess { s ->
                loadSettings()
                reloadPlaylists()
                reloadUserApis()
                loadPlayHistory()
                showToast("已从本地文件恢复 ${s.playlists_restored} 个歌单、${s.tracks_restored} 首歌曲")
            }.onFailure { showToast("恢复失败: ${it.message}") }
        }
    }

    fun runSync(mode: String = "merge") {
        viewModelScope.launch {
            runCatching {
                withContext(Dispatchers.IO) { engine.runSync(mode) }
            }.onSuccess {
                reloadPlaylists()
                showToast("同步完成: $it")
            }.onFailure { showToast("同步失败: ${it.message}") }
        }
    }
}
