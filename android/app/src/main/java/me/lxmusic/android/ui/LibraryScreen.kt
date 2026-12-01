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
import androidx.compose.ui.graphics.Color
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
    var renameTarget by remember { mutableStateOf<Playlist?>(null) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding(),
    ) {
        // Header + sub-tab switcher
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text("音乐库", style = MaterialTheme.typography.headlineMedium)

            if (subTab == 0) {
                FilledTonalIconButton(onClick = { showCreateDialog = true }) {
                    Icon(Icons.Default.Add, contentDescription = "新建歌单")
                }
            }
        }

        // Sub-tab pills
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(MaterialTheme.colorScheme.surfaceContainer)
                .padding(4.dp),
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            listOf("我的歌单", "最近播放", "下载管理").forEachIndexed { idx, label ->
                val selected = subTab == idx
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(9.dp))
                        .background(if (selected) MaterialTheme.colorScheme.primary else Color.Transparent)
                        .clickable {
                            subTab = idx
                            if (idx == 1) vm.loadPlayHistory()
                            if (idx == 2) vm.reloadDownloads()
                        }
                        .padding(vertical = 8.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = label,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = if (selected) MaterialTheme.colorScheme.onPrimary
                        else MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }
            }
        }

        Spacer(Modifier.height(10.dp))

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
            2 -> DownloadsSubTab(vm = vm)
        }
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
                FilterChip(
                    selected = pl.id == selectedId,
                    onClick = { vm.selectPlaylist(pl.id) },
                    label = { Text("${pl.name} (${pl.track_count})", fontSize = 13.sp) },
                    shape = CircleShape,
                )
            }
        }

        // Active playlist toolbar
        if (activePlaylist != null) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                if (tracks.isNotEmpty()) {
                    FilledTonalButton(
                        onClick = { vm.playAll(tracks) },
                        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp),
                        modifier = Modifier.height(34.dp),
                    ) {
                        Icon(Icons.Default.PlayArrow, null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(4.dp))
                        Text("播放全部 (${tracks.size})", fontSize = 13.sp)
                    }
                }
                Spacer(Modifier.weight(1f))
                if (!activePlaylist.is_system) {
                    IconButton(onClick = { onRenamePlaylist(activePlaylist) }, modifier = Modifier.size(36.dp)) {
                        Icon(Icons.Default.Edit, contentDescription = "重命名", modifier = Modifier.size(18.dp))
                    }
                    IconButton(onClick = { vm.deletePlaylist(activePlaylist.id) }, modifier = Modifier.size(36.dp)) {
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
                        Icons.Default.MusicOff,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.5f),
                        modifier = Modifier.size(44.dp),
                    )
                    Spacer(Modifier.height(8.dp))
                    Text("歌单里还没有歌曲", color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        } else {
            LazyColumn(
                contentPadding = PaddingValues(start = 10.dp, end = 10.dp, bottom = 16.dp),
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
                contentPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp),
                modifier = Modifier.height(34.dp),
            ) {
                Icon(Icons.Default.PlayArrow, null, modifier = Modifier.size(18.dp))
                Spacer(Modifier.width(4.dp))
                Text("播放全部", fontSize = 13.sp)
            }
        }

        LazyColumn(
            contentPadding = PaddingValues(start = 10.dp, end = 10.dp, bottom = 16.dp),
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
private fun DownloadsSubTab(vm: MusicViewModel) {
    val downloads by vm.downloads.collectAsState()

    if (downloads.isEmpty()) {
        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Icon(
                    Icons.Default.DownloadDone,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.5f),
                    modifier = Modifier.size(44.dp),
                )
                Spacer(Modifier.height(8.dp))
                Text("暂无下载任务", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        return
    }

    LazyColumn(
        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 6.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        modifier = Modifier.fillMaxSize(),
    ) {
        items(downloads, key = { it.id }) { task ->
            Surface(
                shape = RoundedCornerShape(12.dp),
                color = MaterialTheme.colorScheme.surfaceContainer,
                modifier = Modifier.fillMaxWidth(),
            ) {
                Row(
                    modifier = Modifier.padding(12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    AlbumArtwork(url = task.track.meta.pic_url, size = 44.dp, cornerRadius = 8.dp)
                    Spacer(Modifier.width(12.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text(task.track.name, maxLines = 1, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.Medium)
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
}
