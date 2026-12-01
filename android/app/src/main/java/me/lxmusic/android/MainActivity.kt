package me.lxmusic.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import me.lxmusic.android.ui.*

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            val vm: MusicViewModel = viewModel()
            val settings by vm.settings.collectAsState()
            var appearanceMode by remember { mutableStateOf("dark") }

            val strings = stringsForLanguage(settings.extra["app.language"])
            CompositionLocalProvider(LocalStrings provides strings) {
                LxMusicTheme(
                    themeId = settings.theme_id,
                    appearanceMode = appearanceMode,
                ) {
                    LxMusicAndroidApp(
                        vm = vm,
                        appearanceMode = appearanceMode,
                        onChangeAppearanceMode = { appearanceMode = it },
                    )
                }
            }
        }
    }
}

@Composable
fun LxMusicAndroidApp(
    vm: MusicViewModel,
    appearanceMode: String,
    onChangeAppearanceMode: (String) -> Unit,
) {
    var tab by remember { mutableIntStateOf(0) }
    var showNowPlaying by remember { mutableStateOf(false) }
    var showQueueSheet by remember { mutableStateOf(false) }
    var actionSheetTrack by remember { mutableStateOf<Pair<MusicTrack, String?>?>(null) }
    var addToPlaylistTrack by remember { mutableStateOf<MusicTrack?>(null) }

    val currentTrack by vm.currentTrack.collectAsState()
    val currentArtwork by vm.currentArtwork.collectAsState()
    val isPlaying by vm.isPlaying.collectAsState()
    val isBuffering by vm.isBuffering.collectAsState()
    val currentLyric by vm.currentLyric.collectAsState()
    val positionMs by vm.positionMs.collectAsState()
    val durationMs by vm.durationMs.collectAsState()
    val queue by vm.queue.collectAsState()
    val queueIndex by vm.queueIndex.collectAsState()
    val playlists by vm.playlists.collectAsState()
    val lovedIds by vm.lovedIds.collectAsState()
    val toast by vm.toast.collectAsState()
    val openedSongList by vm.openedSongList.collectAsState()

    val progress = if (durationMs > 0L) (positionMs.toFloat() / durationMs.toFloat()).coerceIn(0f, 1f) else 0f

    BackHandler(enabled = showNowPlaying) {
        showNowPlaying = false
    }
    BackHandler(enabled = !showNowPlaying && tab == 0 && openedSongList != null) {
        vm.closeSongList()
    }

    Box(modifier = Modifier.fillMaxSize()) {
        Scaffold(
            containerColor = MaterialTheme.colorScheme.background,
            contentWindowInsets = WindowInsets(0, 0, 0, 0),
            bottomBar = {
                Column(modifier = Modifier.navigationBarsPadding()) {
                    FloatingMiniPlayer(
                        track = currentTrack,
                        artworkUrl = currentArtwork,
                        lyric = currentLyric,
                        isPlaying = isPlaying,
                        isBuffering = isBuffering,
                        progress = progress,
                        onOpenNowPlaying = { showNowPlaying = true },
                        onTogglePlay = { vm.togglePlayPause() },
                        onNext = { vm.playNext() },
                        onOpenQueue = { showQueueSheet = true },
                    )

                    NavigationBar(
                        containerColor = MaterialTheme.colorScheme.surfaceContainerLowest.copy(alpha = 0.98f),
                        tonalElevation = 0.dp,
                        modifier = Modifier.height(68.dp),
                    ) {
                        val navColors = NavigationBarItemDefaults.colors(
                            selectedIconColor = MaterialTheme.colorScheme.primary,
                            selectedTextColor = MaterialTheme.colorScheme.primary,
                            indicatorColor = MaterialTheme.colorScheme.primary.copy(alpha = 0.14f),
                            unselectedIconColor = MaterialTheme.colorScheme.onSurfaceVariant,
                            unselectedTextColor = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        val s = LocalStrings.current
                        NavigationBarItem(
                            selected = tab == 0,
                            onClick = { tab = 0 },
                            colors = navColors,
                            icon = { Icon(Icons.Default.Explore, contentDescription = null) },
                            label = { Text(s.navDiscover) },
                        )
                        NavigationBarItem(
                            selected = tab == 1,
                            onClick = { tab = 1 },
                            colors = navColors,
                            icon = { Icon(Icons.Default.Search, contentDescription = null) },
                            label = { Text(s.navSearch) },
                        )
                        NavigationBarItem(
                            selected = tab == 2,
                            onClick = { tab = 2 },
                            colors = navColors,
                            icon = { Icon(Icons.Default.LibraryMusic, contentDescription = null) },
                            label = { Text(s.navLibrary) },
                        )
                        NavigationBarItem(
                            selected = tab == 3,
                            onClick = { tab = 3 },
                            colors = navColors,
                            icon = { Icon(Icons.Default.Settings, contentDescription = null) },
                            label = { Text(s.navSettings) },
                        )
                    }
                }
            },
        ) { padding ->
            Box(
                modifier = Modifier
                    .padding(padding)
                    .fillMaxSize()
            ) {
                when (tab) {
                    0 -> DiscoverScreen(
                        vm = vm,
                        onTrackMore = { track -> actionSheetTrack = track to null },
                    )
                    1 -> SearchScreen(
                        vm = vm,
                        onTrackMore = { track -> actionSheetTrack = track to null },
                    )
                    2 -> LibraryScreen(
                        vm = vm,
                        onTrackMore = { track, playlistId -> actionSheetTrack = track to playlistId },
                    )
                    3 -> SettingsScreen(
                        vm = vm,
                        appearanceMode = appearanceMode,
                        onChangeAppearanceMode = onChangeAppearanceMode,
                    )
                }
            }
        }

        // Full-Screen Immersive Now Playing Sheet
        AnimatedVisibility(
            visible = showNowPlaying && currentTrack != null,
            enter = slideInVertically(initialOffsetY = { it }) + fadeIn(),
            exit = slideOutVertically(targetOffsetY = { it }) + fadeOut(),
        ) {
            NowPlayingScreen(
                vm = vm,
                onClose = { showNowPlaying = false },
                onOpenQueue = { showQueueSheet = true },
                onRequestAddToPlaylist = { addToPlaylistTrack = it },
            )
        }

        // Floating Toast Banner
        AnimatedVisibility(
            visible = toast != null,
            enter = fadeIn(),
            exit = fadeOut(),
            modifier = Modifier
                .align(Alignment.TopCenter)
                .statusBarsPadding()
                .padding(top = 12.dp, start = 20.dp, end = 20.dp),
        ) {
            Surface(
                shape = RoundedCornerShape(24.dp),
                color = MaterialTheme.colorScheme.inverseSurface,
                shadowElevation = 6.dp,
            ) {
                Text(
                    text = toast ?: "",
                    color = MaterialTheme.colorScheme.inverseOnSurface,
                    style = MaterialTheme.typography.bodyMedium,
                    modifier = Modifier.padding(horizontal = 18.dp, vertical = 10.dp),
                )
            }
        }
    }

    // Track Action Bottom Sheet
    actionSheetTrack?.let { (track, playlistId) ->
        TrackActionSheet(
            track = track,
            isLoved = lovedIds.contains(track.id),
            removablePlaylistId = playlistId,
            onDismiss = { actionSheetTrack = null },
            onPlayNext = { vm.playNextInQueue(track) },
            onToggleLove = { vm.toggleLove(track) },
            onAddToPlaylist = { addToPlaylistTrack = track },
            onDownload = { vm.startDownload(track) },
            onRemoveFromPlaylist = if (playlistId != null) {
                { vm.removeTrackFromPlaylist(playlistId, track.id) }
            } else null,
        )
    }

    // Add To Playlist Dialog
    addToPlaylistTrack?.let { track ->
        AddToPlaylistDialog(
            playlists = playlists,
            onDismiss = { addToPlaylistTrack = null },
            onSelect = { pl -> vm.addTrackToPlaylist(pl.id, track, pl.name) },
            onCreateNew = { name -> vm.createPlaylist(name) },
        )
    }

    // Play Queue Bottom Sheet
    if (showQueueSheet) {
        QueueBottomSheet(
            queue = queue,
            currentIndex = queueIndex,
            onDismiss = { showQueueSheet = false },
            onPlayAt = { idx ->
                queue.getOrNull(idx)?.let { vm.playTrack(it, queue) }
            },
            onRemoveAt = { idx -> vm.removeFromQueue(idx) },
            onClearAll = { vm.clearQueue() },
        )
    }
}
