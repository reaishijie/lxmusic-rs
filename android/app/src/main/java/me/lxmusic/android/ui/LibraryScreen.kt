package me.lxmusic.android.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import me.lxmusic.android.*

@Composable
fun LibraryScreen(
    vm: MusicViewModel,
    onTrackMore: (MusicTrack, String?) -> Unit,
) {
    var subTab by remember { mutableIntStateOf(0) } // 0: 歌单, 1: 最近播放, 2: 下载
    var showCreateDialog by remember { mutableStateOf(false) }
    var showImportDialog by remember { mutableStateOf(false) }
    var renameTarget by remember { mutableStateOf<Playlist?>(null) }

    val s = LocalStrings.current
    val lovedIds by vm.lovedIds.collectAsState()
    val history by vm.playHistory.collectAsState()
    val downloads by vm.downloads.collectAsState()

    Column(
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding(),
    ) {
        // Header
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(s.navLibrary, style = MaterialTheme.typography.headlineMedium)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                FilledTonalButton(
                    onClick = { showImportDialog = true },
                    shape = CircleShape,
                    contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp),
                    modifier = Modifier.height(34.dp),
                ) {
                    Icon(Icons.Default.Link, contentDescription = null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(4.dp))
                    Text(s.onlineImport, fontSize = 12.5.sp)
                }
                FilledTonalButton(
                    onClick = { showCreateDialog = true },
                    shape = CircleShape,
                    contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp),
                    modifier = Modifier.height(34.dp),
                ) {
                    Icon(Icons.Default.Add, contentDescription = null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(4.dp))
                    Text(s.newPlaylist, fontSize = 12.5.sp)
                }
            }
        }

        // Modern Quick Access Cards
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            QuickAccessCard(
                title = s.myFavorites,
                subtitle = "${lovedIds.size}",
                icon = Icons.Default.Favorite,
                gradient = listOf(Color(0xFF47162B), Color(0xFF8C214A)),
                accent = Color(0xFFFF6B9D),
                selected = subTab == 0,
                onClick = {
                    subTab = 0
                    vm.selectPlaylist("love")
                },
                modifier = Modifier.weight(1f),
            )
            QuickAccessCard(
                title = s.recentPlays,
                subtitle = "${history.size}",
                icon = Icons.Default.History,
                gradient = listOf(Color(0xFF102A3A), Color(0xFF184C6B)),
                accent = Color(0xFF56C2FF),
                selected = subTab == 1,
                onClick = {
                    subTab = 1
                    vm.loadPlayHistory()
                },
                modifier = Modifier.weight(1f),
            )
            QuickAccessCard(
                title = s.downloads,
                subtitle = "${downloads.size}",
                icon = Icons.Default.DownloadDone,
                gradient = listOf(Color(0xFF123026), Color(0xFF1A5742)),
                accent = Color(0xFF34D399),
                selected = subTab == 2,
                onClick = {
                    subTab = 2
                    vm.reloadDownloads()
                },
                modifier = Modifier.weight(1f),
            )
        }

        Spacer(Modifier.height(14.dp))

        when (subTab) {
            0 -> MyPlaylistsSubTab(
                vm = vm,
                onTrackMore = onTrackMore,
                onRenamePlaylist = { renameTarget = it },
            )
            1 -> PlayHistorySubTab(
                vm = vm,
                onTrackMore = { onTrackMore(it, null) },
            )
            2 -> DownloadsSubTab(
                vm = vm,
                onTrackMore = { onTrackMore(it, null) },
            )
        }
    }

    if (showImportDialog) {
        var linkOrId by remember { mutableStateOf("") }
        var sourceHint by remember { mutableStateOf("auto") }
        var importing by remember { mutableStateOf(false) }

        AlertDialog(
            onDismissRequest = { if (!importing) showImportDialog = false },
            title = { Text("在线导入歌单") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        text = "支持网易云、QQ音乐、酷我、酷狗、咪咕的歌单链接、分享文案（自动解析短链）或纯 ID。",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        items(listOf("auto" to "自动识别") + MUSIC_SOURCES) { (id, label) ->
                            ModernPillChip(
                                label = label,
                                selected = sourceHint == id,
                                onClick = { sourceHint = id },
                            )
                        }
                    }
                    OutlinedTextField(
                        value = linkOrId,
                        onValueChange = { linkOrId = it },
                        placeholder = { Text("粘贴歌单链接、分享文案或 ID") },
                        singleLine = false,
                        maxLines = 3,
                        shape = RoundedCornerShape(12.dp),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
            },
            confirmButton = {
                TextButton(
                    enabled = !importing && linkOrId.isNotBlank(),
                    onClick = {
                        importing = true
                        vm.importOnlinePlaylist(sourceHint, linkOrId) { ok ->
                            importing = false
                            if (ok) {
                                subTab = 0
                                showImportDialog = false
                            }
                        }
                    }
                ) { Text(if (importing) "导入中..." else "开始导入") }
            },
            dismissButton = {
                TextButton(
                    enabled = !importing,
                    onClick = { showImportDialog = false }
                ) { Text("取消") }
            },
        )
    }

    if (showCreateDialog) {
        var name by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { showCreateDialog = false },
            title = { Text("新建歌单") },
            text = {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    placeholder = { Text("输入歌单名称") },
                    singleLine = true,
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        if (name.isNotBlank()) {
                            vm.createPlaylist(name)
                            showCreateDialog = false
                        }
                    }
                ) { Text("创建") }
            },
            dismissButton = {
                TextButton(onClick = { showCreateDialog = false }) { Text("取消") }
            },
        )
    }

    renameTarget?.let { target ->
        var name by remember(target.id) { mutableStateOf(target.name) }
        AlertDialog(
            onDismissRequest = { renameTarget = null },
            title = { Text("重命名歌单") },
            text = {
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    singleLine = true,
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        if (name.isNotBlank()) {
                            vm.renamePlaylist(target.id, name)
                            renameTarget = null
                        }
                    }
                ) { Text("保存") }
            },
            dismissButton = {
                TextButton(onClick = { renameTarget = null }) { Text("取消") }
            },
        )
    }
}

@Composable
private fun QuickAccessCard(
    title: String,
    subtitle: String,
    icon: ImageVector,
    gradient: List<Color>,
    accent: Color,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Box(
        modifier = modifier
            .height(82.dp)
            .clip(RoundedCornerShape(16.dp))
            .background(Brush.linearGradient(gradient))
            .clickable(onClick = onClick)
            .padding(12.dp),
    ) {
        Column(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.SpaceBetween,
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Icon(icon, contentDescription = null, tint = accent, modifier = Modifier.size(20.dp))
                if (selected) {
                    Box(
                        modifier = Modifier
                            .size(7.dp)
                            .clip(CircleShape)
                            .background(accent)
                    )
                }
            }
            Column {
                Text(title, color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold, maxLines = 1)
                Text(subtitle, color = Color.White.copy(alpha = 0.72f), fontSize = 11.sp)
            }
        }
    }
}

@Composable
private fun MyPlaylistsSubTab(
    vm: MusicViewModel,
    onTrackMore: (MusicTrack, String?) -> Unit,
    onRenamePlaylist: (Playlist) -> Unit,
) {
    val playlists by vm.playlists.collectAsState()
    val selectedId by vm.selectedPlaylistId.collectAsState()
    val tracks by vm.playlistTracks.collectAsState()
    val currentTrack by vm.currentTrack.collectAsState()
    val lovedIds by vm.lovedIds.collectAsState()

    val activePlaylist = playlists.firstOrNull { it.id == selectedId }

    Column(modifier = Modifier.fillMaxSize()) {
        LazyRow(
            contentPadding = PaddingValues(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            items(playlists, key = { it.id }) { pl ->
                ModernPillChip(
                    label = "${pl.name} (${pl.track_count})",
                    selected = pl.id == selectedId,
                    onClick = { vm.selectPlaylist(pl.id) },
                )
            }
        }

        if (activePlaylist != null) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (tracks.isNotEmpty()) {
                    FilledTonalButton(
                        onClick = { vm.playAll(tracks) },
                        shape = CircleShape,
                        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp),
                        modifier = Modifier.height(34.dp),
                    ) {
                        Icon(Icons.Default.PlayArrow, null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("播放全部 (${tracks.size})", fontSize = 12.5.sp)
                    }
                }
                Spacer(Modifier.weight(1f))
                if (!activePlaylist.is_system) {
                    IconButton(onClick = { onRenamePlaylist(activePlaylist) }, modifier = Modifier.size(34.dp)) {
                        Icon(Icons.Default.Edit, contentDescription = "重命名", modifier = Modifier.size(18.dp))
                    }
                    IconButton(onClick = { vm.deletePlaylist(activePlaylist.id) }, modifier = Modifier.size(34.dp)) {
                        Icon(
                            Icons.Default.DeleteOutline,
                            contentDescription = "删除歌单",
                            tint = MaterialTheme.colorScheme.error,
                            modifier = Modifier.size(18.dp),
                        )
                    }
                }
            }
        }

        if (tracks.isEmpty()) {
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Icon(
                        Icons.Default.LibraryMusic,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.45f),
                        modifier = Modifier.size(44.dp),
                    )
                    Spacer(Modifier.height(8.dp))
                    Text("歌单里还没有歌曲", color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        } else {
            LazyColumn(
                contentPadding = PaddingValues(start = 10.dp, end = 10.dp, bottom = 18.dp),
                modifier = Modifier.fillMaxSize(),
            ) {
                itemsIndexed(tracks, key = { idx, t -> "${t.id}_$idx" }) { idx, track ->
                    TrackRow(
                        track = track,
                        index = idx + 1,
                        isActive = currentTrack?.id == track.id,
                        isLoved = lovedIds.contains(track.id),
                        onClick = { vm.playTrack(track, tracks) },
                        onMoreClick = { onTrackMore(track, selectedId) },
                    )
                }
            }
        }
    }
}

@Composable
private fun PlayHistorySubTab(
    vm: MusicViewModel,
    onTrackMore: (MusicTrack) -> Unit,
) {
    val history by vm.playHistory.collectAsState()
    val currentTrack by vm.currentTrack.collectAsState()
    val lovedIds by vm.lovedIds.collectAsState()

    if (history.isEmpty()) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Text("暂无最近播放记录", color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }

    Column(modifier = Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text("最近播放 ${history.size} 首", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            FilledTonalButton(
                onClick = { vm.playAll(history) },
                shape = CircleShape,
                contentPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp),
                modifier = Modifier.height(34.dp),
            ) {
                Icon(Icons.Default.PlayArrow, null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(4.dp))
                Text("播放全部", fontSize = 12.5.sp)
            }
        }

        LazyColumn(
            contentPadding = PaddingValues(start = 10.dp, end = 10.dp, bottom = 18.dp),
            modifier = Modifier.fillMaxSize(),
        ) {
            itemsIndexed(history, key = { idx, t -> "${t.id}_$idx" }) { idx, track ->
                TrackRow(
                    track = track,
                    index = idx + 1,
                    isActive = currentTrack?.id == track.id,
                    isLoved = lovedIds.contains(track.id),
                    onClick = { vm.playTrack(track, history) },
                    onMoreClick = { onTrackMore(track) },
                )
            }
        }
    }
}

@Composable
private fun DownloadsSubTab(
    vm: MusicViewModel,
    onTrackMore: (MusicTrack) -> Unit,
) {
    val downloads by vm.downloads.collectAsState()
    val currentTrack by vm.currentTrack.collectAsState()
    val lovedIds by vm.lovedIds.collectAsState()

    val activeTasks = remember(downloads) {
        downloads.filter { !it.status.equals("Completed", ignoreCase = true) }
    }
    val completedTasks = remember(downloads) {
        downloads.filter { it.status.equals("Completed", ignoreCase = true) }
    }

    fun playableTrack(task: DownloadTask): MusicTrack =
        task.track.copy(meta = task.track.meta.copy(file_path = task.file_path))

    if (downloads.isEmpty()) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Icon(
                    Icons.Default.DownloadDone,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.45f),
                    modifier = Modifier.size(44.dp),
                )
                Spacer(Modifier.height(8.dp))
                Text("暂无下载任务", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        return
    }

    Column(modifier = Modifier.fillMaxSize()) {
        if (completedTasks.isNotEmpty()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(
                    text = "已下载 ${completedTasks.size} 首（支持离线播放）",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                FilledTonalButton(
                    onClick = { vm.playAll(completedTasks.map { playableTrack(it) }) },
                    shape = CircleShape,
                    contentPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp),
                    modifier = Modifier.height(34.dp),
                ) {
                    Icon(Icons.Default.PlayArrow, null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(4.dp))
                    Text("播放全部", fontSize = 12.5.sp)
                }
            }
        }

        LazyColumn(
            contentPadding = PaddingValues(start = 10.dp, end = 10.dp, top = 4.dp, bottom = 18.dp),
            modifier = Modifier.fillMaxSize(),
        ) {
            if (activeTasks.isNotEmpty()) {
                items(activeTasks, key = { it.id }) { task ->
                    Surface(
                        shape = RoundedCornerShape(14.dp),
                        color = MaterialTheme.colorScheme.surfaceContainer,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 6.dp, vertical = 4.dp),
                    ) {
                        Row(
                            modifier = Modifier.padding(12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            AlbumArtwork(url = task.track.meta.pic_url, size = 44.dp, cornerRadius = 10.dp)
                            Spacer(Modifier.width(12.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(task.track.name, maxLines = 1, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.SemiBold)
                                Spacer(Modifier.height(2.dp))
                                Text(
                                    text = "${task.track.singer} · ${task.quality.uppercase()} · ${task.status_text.ifBlank { task.status }}",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            IconButton(onClick = { vm.deleteDownload(task.id) }) {
                                Icon(
                                    Icons.Default.DeleteOutline,
                                    contentDescription = "删除下载",
                                    tint = MaterialTheme.colorScheme.error,
                                    modifier = Modifier.size(20.dp),
                                )
                            }
                        }
                    }
                }
            }

            itemsIndexed(completedTasks, key = { idx, t -> "${t.id}_$idx" }) { idx, task ->
                val track = playableTrack(task)
                TrackRow(
                    track = track,
                    index = idx + 1,
                    isActive = currentTrack?.id == track.id,
                    isLoved = lovedIds.contains(track.id),
                    onClick = {
                        val queue = completedTasks.map { playableTrack(it) }
                        vm.playTrack(track, queue)
                    },
                    onMoreClick = { onTrackMore(track) },
                )
            }
        }
    }
}
