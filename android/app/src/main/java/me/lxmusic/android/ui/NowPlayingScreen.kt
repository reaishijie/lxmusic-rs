package me.lxmusic.android.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.PlaylistAdd
import androidx.compose.material.icons.automirrored.filled.QueueMusic
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import me.lxmusic.android.*

@Composable
fun NowPlayingScreen(
    vm: MusicViewModel,
    onClose: () -> Unit,
    onOpenQueue: () -> Unit,
    onRequestAddToPlaylist: (MusicTrack) -> Unit,
) {
    val track by vm.currentTrack.collectAsState()
    val artworkUrl by vm.currentArtwork.collectAsState()
    val quality by vm.currentQuality.collectAsState()
    val isPlaying by vm.isPlaying.collectAsState()
    val isBuffering by vm.isBuffering.collectAsState()
    val positionMs by vm.positionMs.collectAsState()
    val durationMs by vm.durationMs.collectAsState()
    val playMode by vm.playMode.collectAsState()
    val lyricLines by vm.lyricLines.collectAsState()
    val activeLyricIndex by vm.activeLyricIndex.collectAsState()
    val lyricOffsetMs by vm.lyricOffsetMs.collectAsState()
    val lovedIds by vm.lovedIds.collectAsState()
    val settings by vm.settings.collectAsState()

    var showLyrics by remember { mutableStateOf(false) }
    var isDraggingSlider by remember { mutableStateOf(false) }
    var dragFraction by remember { mutableFloatStateOf(0f) }

    val activeTrack = track ?: return
    val isLoved = lovedIds.contains(activeTrack.id)
    val resolvedArt = artworkUrl ?: activeTrack.meta.pic_url
    val accent = MaterialTheme.colorScheme.primary

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color(0xFF0A0D12))
    ) {
        // Blurred ambient artwork backdrop
        if (!resolvedArt.isNullOrBlank()) {
            AsyncImage(
                model = resolvedArt,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier
                    .fillMaxSize()
                    .blur(64.dp)
                    .alpha(0.38f),
            )
        }
        // Rich dark gradient scrim for legibility
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(
                    Brush.verticalGradient(
                        colors = listOf(
                            Color(0xBB0A0D12),
                            accent.copy(alpha = 0.14f),
                            Color(0xEE090C10),
                        )
                    )
                )
        )

        Column(
            modifier = Modifier
                .fillMaxSize()
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(horizontal = 24.dp, vertical = 12.dp),
        ) {
            // Top bar
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                IconButton(onClick = onClose) {
                    Icon(
                        imageVector = Icons.Default.KeyboardArrowDown,
                        contentDescription = "收起播放器",
                        tint = Color.White,
                        modifier = Modifier.size(30.dp),
                    )
                }

                // Cover / Lyrics switcher pill
                Row(
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.12f))
                        .padding(3.dp),
                ) {
                    listOf(false to "封面", true to "歌词").forEach { (isLyricTab, label) ->
                        val selected = showLyrics == isLyricTab
                        Box(
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(if (selected) Color.White.copy(alpha = 0.22f) else Color.Transparent)
                                .clickable { showLyrics = isLyricTab }
                                .padding(horizontal = 16.dp, vertical = 6.dp),
                        ) {
                            Text(
                                text = label,
                                color = if (selected) Color.White else Color.White.copy(alpha = 0.65f),
                                fontSize = 13.sp,
                                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                            )
                        }
                    }
                }

                // Quality pill
                Box(
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .background(accent.copy(alpha = 0.22f))
                        .padding(horizontal = 8.dp, vertical = 4.dp),
                ) {
                    Text(
                        text = (quality ?: settings.preferred_quality).uppercase(),
                        color = accent,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold,
                    )
                }
            }

            Spacer(Modifier.height(14.dp))

            // Main center content: Cover OR Full Synced Lyrics
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth(),
                contentAlignment = Alignment.Center,
            ) {
                AnimatedContent(targetState = showLyrics, label = "player_mode") { lyricsMode ->
                    if (!lyricsMode) {
                        Column(
                            modifier = Modifier.fillMaxSize(),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Center,
                        ) {
                            AlbumArtwork(
                                url = resolvedArt,
                                size = 280.dp,
                                cornerRadius = 22.dp,
                                modifier = Modifier
                                    .shadow(24.dp, RoundedCornerShape(22.dp))
                                    .clickable { showLyrics = true },
                            )
                            Spacer(Modifier.height(28.dp))

                            // Title + Love + Actions
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = activeTrack.name,
                                        color = Color.White,
                                        fontSize = 21.sp,
                                        fontWeight = FontWeight.Bold,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                    Spacer(Modifier.height(4.dp))
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    ) {
                                        SourceBadge(activeTrack.source)
                                        Text(
                                            text = buildString {
                                                append(activeTrack.singer)
                                                if (activeTrack.meta.album_name.isNotBlank()) {
                                                    append(" · ")
                                                    append(activeTrack.meta.album_name)
                                                }
                                            },
                                            color = Color.White.copy(alpha = 0.72f),
                                            fontSize = 14.sp,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                    }
                                }
                                IconButton(onClick = { vm.toggleLove(activeTrack) }) {
                                    Icon(
                                        imageVector = if (isLoved) Icons.Default.Favorite else Icons.Default.FavoriteBorder,
                                        contentDescription = "收藏",
                                        tint = if (isLoved) Color(0xFFFF5A7E) else Color.White.copy(alpha = 0.85f),
                                    )
                                }
                                IconButton(onClick = { onRequestAddToPlaylist(activeTrack) }) {
                                    Icon(
                                        imageVector = Icons.AutoMirrored.Filled.PlaylistAdd,
                                        contentDescription = "添加到歌单",
                                        tint = Color.White.copy(alpha = 0.85f),
                                    )
                                }
                                IconButton(onClick = { vm.startDownload(activeTrack) }) {
                                    Icon(
                                        imageVector = Icons.Default.Download,
                                        contentDescription = "下载",
                                        tint = Color.White.copy(alpha = 0.85f),
                                    )
                                }
                            }

                            Spacer(Modifier.height(14.dp))
                            // Active lyric preview snippet
                            val activeLine = lyricLines.getOrNull(activeLyricIndex)
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(10.dp))
                                    .clickable { showLyrics = true }
                                    .padding(vertical = 6.dp),
                                horizontalAlignment = Alignment.Start,
                            ) {
                                Text(
                                    text = activeLine?.text ?: "点击查看同步歌词",
                                    color = accent,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                if (settings.show_translation && !activeLine?.translation.isNullOrBlank()) {
                                    Text(
                                        text = activeLine?.translation ?: "",
                                        color = Color.White.copy(alpha = 0.6f),
                                        fontSize = 12.5.sp,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                            }
                        }
                    } else {
                        // Full-screen scrolling synced lyrics + time offset bar
                        Column(
                            modifier = Modifier.fillMaxSize(),
                            horizontalAlignment = Alignment.CenterHorizontally,
                        ) {
                            Row(
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                modifier = Modifier.padding(bottom = 8.dp),
                            ) {
                                Surface(
                                    shape = CircleShape,
                                    color = Color.White.copy(alpha = 0.14f),
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .clickable { vm.adjustLyricOffset(-500L) },
                                ) {
                                    Text("-0.5s", color = Color.White, fontSize = 12.sp, modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp))
                                }
                                Surface(
                                    shape = CircleShape,
                                    color = if (lyricOffsetMs == 0L) Color.White.copy(alpha = 0.10f) else accent.copy(alpha = 0.30f),
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .clickable { vm.resetLyricOffset() },
                                ) {
                                    val sec = lyricOffsetMs / 1000.0
                                    val label = if (lyricOffsetMs == 0L) "歌词同步" else "偏移 %+.1fs".format(sec)
                                    Text(label, color = Color.White, fontSize = 12.sp, modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp))
                                }
                                Surface(
                                    shape = CircleShape,
                                    color = Color.White.copy(alpha = 0.14f),
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .clickable { vm.adjustLyricOffset(500L) },
                                ) {
                                    Text("+0.5s", color = Color.White, fontSize = 12.sp, modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp))
                                }
                            }
                            SyncedLyricsView(
                                lines = lyricLines,
                                activeIndex = activeLyricIndex,
                                showTranslation = settings.show_translation,
                                accentColor = accent,
                                onSeekTo = { vm.seekTo((it - lyricOffsetMs).coerceAtLeast(0L)) },
                            )
                        }
                    }
                }
            }

            Spacer(Modifier.height(12.dp))

            // Progress Slider + Timestamps
            val safeDuration = durationMs.coerceAtLeast(1L)
            val displayFraction = if (isDraggingSlider) dragFraction else (positionMs.toFloat() / safeDuration.toFloat()).coerceIn(0f, 1f)
            val displayPosMs = if (isDraggingSlider) (dragFraction * safeDuration).toLong() else positionMs

            Slider(
                value = displayFraction,
                onValueChange = {
                    isDraggingSlider = true
                    dragFraction = it
                },
                onValueChangeFinished = {
                    vm.seekTo((dragFraction * safeDuration).toLong())
                    isDraggingSlider = false
                },
                colors = SliderDefaults.colors(
                    thumbColor = Color.White,
                    activeTrackColor = accent,
                    inactiveTrackColor = Color.White.copy(alpha = 0.22f),
                ),
                modifier = Modifier.fillMaxWidth(),
            )

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .offset(y = (-6).dp),
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(formatTimeMs(displayPosMs), color = Color.White.copy(alpha = 0.65f), fontSize = 12.sp)
                Text(formatTimeMs(durationMs), color = Color.White.copy(alpha = 0.65f), fontSize = 12.sp)
            }

            Spacer(Modifier.height(8.dp))

            // Transport Controls
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(bottom = 12.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IconButton(onClick = { vm.cyclePlayMode() }) {
                    val modeIcon = when (playMode) {
                        PlayMode.LIST_LOOP -> Icons.Default.Repeat
                        PlayMode.SHUFFLE -> Icons.Default.Shuffle
                        PlayMode.SINGLE_LOOP -> Icons.Default.RepeatOne
                    }
                    Icon(modeIcon, contentDescription = playMode.label, tint = Color.White.copy(alpha = 0.85f))
                }

                IconButton(onClick = { vm.playPrevious() }, modifier = Modifier.size(48.dp)) {
                    Icon(Icons.Default.SkipPrevious, contentDescription = "上一首", tint = Color.White, modifier = Modifier.size(34.dp))
                }

                Box(
                    modifier = Modifier
                        .size(68.dp)
                        .clip(CircleShape)
                        .background(accent)
                        .clickable { vm.togglePlayPause() },
                    contentAlignment = Alignment.Center,
                ) {
                    if (isBuffering) {
                        CircularProgressIndicator(
                            color = Color(0xFF06130E),
                            strokeWidth = 2.5.dp,
                            modifier = Modifier.size(28.dp),
                        )
                    } else {
                        Icon(
                            imageVector = if (isPlaying) Icons.Default.Pause else Icons.Default.PlayArrow,
                            contentDescription = "播放/暂停",
                            tint = Color(0xFF06130E),
                            modifier = Modifier.size(36.dp),
                        )
                    }
                }

                IconButton(onClick = { vm.playNext() }, modifier = Modifier.size(48.dp)) {
                    Icon(Icons.Default.SkipNext, contentDescription = "下一首", tint = Color.White, modifier = Modifier.size(34.dp))
                }

                IconButton(onClick = onOpenQueue) {
                    Icon(Icons.AutoMirrored.Filled.QueueMusic, contentDescription = "播放队列", tint = Color.White.copy(alpha = 0.85f))
                }
            }
        }
    }
}

@Composable
private fun SyncedLyricsView(
    lines: List<LyricLine>,
    activeIndex: Int,
    showTranslation: Boolean,
    accentColor: Color,
    onSeekTo: (Long) -> Unit,
) {
    val listState = rememberLazyListState()

    LaunchedEffect(activeIndex) {
        if (activeIndex >= 0 && activeIndex < lines.size) {
            listState.animateScrollToItem((activeIndex - 3).coerceAtLeast(0))
        }
    }

    if (lines.isEmpty()) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text(
                text = "暂无歌词",
                color = Color.White.copy(alpha = 0.55f),
                fontSize = 16.sp,
            )
        }
        return
    }

    LazyColumn(
        state = listState,
        contentPadding = PaddingValues(vertical = 80.dp),
        verticalArrangement = Arrangement.spacedBy(18.dp),
        modifier = Modifier.fillMaxSize(),
    ) {
        itemsIndexed(lines) { idx, line ->
            val isActive = idx == activeIndex
            val alpha by animateFloatAsState(if (isActive) 1f else 0.42f, label = "lyric_alpha")
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .clickable { onSeekTo(line.time_ms) }
                    .padding(horizontal = 8.dp, vertical = 4.dp)
                    .alpha(alpha),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Text(
                    text = line.text,
                    color = if (isActive) Color.White else Color.White.copy(alpha = 0.85f),
                    fontSize = if (isActive) 20.sp else 16.sp,
                    fontWeight = if (isActive) FontWeight.Bold else FontWeight.Medium,
                    textAlign = TextAlign.Center,
                    lineHeight = if (isActive) 28.sp else 23.sp,
                )
                if (showTranslation && !line.translation.isNullOrBlank()) {
                    Spacer(Modifier.height(4.dp))
                    Text(
                        text = line.translation,
                        color = if (isActive) accentColor else Color.White.copy(alpha = 0.65f),
                        fontSize = if (isActive) 14.5.sp else 13.sp,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun QueueBottomSheet(
    queue: List<MusicTrack>,
    currentIndex: Int,
    onDismiss: () -> Unit,
    onPlayAt: (Int) -> Unit,
    onRemoveAt: (Int) -> Unit,
    onClearAll: () -> Unit,
) {
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = MaterialTheme.colorScheme.surfaceContainer,
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(max = 460.dp)
                .padding(horizontal = 16.dp)
                .padding(bottom = 24.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text("当前播放队列 (${queue.size})", style = MaterialTheme.typography.titleMedium)
                if (queue.isNotEmpty()) {
                    TextButton(onClick = { onClearAll(); onDismiss() }) {
                        Text("清空", color = MaterialTheme.colorScheme.error)
                    }
                }
            }
            HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
            Spacer(Modifier.height(6.dp))

            if (queue.isEmpty()) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(140.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("播放队列为空", color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            } else {
                LazyColumn(modifier = Modifier.fillMaxWidth()) {
                    itemsIndexed(queue) { idx, track ->
                        val isCurrent = idx == currentIndex
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(
                                    if (isCurrent) MaterialTheme.colorScheme.primary.copy(alpha = 0.12f)
                                    else Color.Transparent
                                )
                                .clickable { onPlayAt(idx) }
                                .padding(horizontal = 8.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            if (isCurrent) {
                                Icon(
                                    Icons.Default.GraphicEq,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.primary,
                                    modifier = Modifier.size(18.dp),
                                )
                                Spacer(Modifier.width(8.dp))
                            }
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = track.name,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    fontWeight = if (isCurrent) FontWeight.Bold else FontWeight.Medium,
                                    color = if (isCurrent) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface,
                                )
                                Text(
                                    text = "${track.singer} · ${sourceLabel(track.source)}",
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                            IconButton(onClick = { onRemoveAt(idx) }, modifier = Modifier.size(34.dp)) {
                                Icon(
                                    Icons.Default.Close,
                                    contentDescription = "移除",
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.size(18.dp),
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}
