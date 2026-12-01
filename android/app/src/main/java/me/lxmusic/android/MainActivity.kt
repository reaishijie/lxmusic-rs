package me.lxmusic.android

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme(
                colorScheme = darkColorScheme(
                    primary = Color(0xFF29B887),
                    secondary = Color(0xFF1A8F6B),
                )
            ) {
                LxMusicAndroidApp()
            }
        }
    }
}

@Composable
fun LxMusicAndroidApp(vm: MusicViewModel = viewModel()) {
    var tab by remember { mutableIntStateOf(0) }
    val currentTrack by vm.currentTrack.collectAsState()
    val isPlaying by vm.isPlaying.collectAsState()
    val currentLyric by vm.currentLyric.collectAsState()
    val toast by vm.toast.collectAsState()

    Scaffold(
        bottomBar = {
            Column {
                if (toast != null) {
                    Surface(color = MaterialTheme.colorScheme.primaryContainer, modifier = Modifier.fillMaxWidth()) {
                        Text(
                            text = toast ?: "",
                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp),
                            style = MaterialTheme.typography.bodySmall
                        )
                    }
                }
                // Mini Player Bar
                Surface(tonalElevation = 4.dp, modifier = Modifier.fillMaxWidth()) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 14.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = currentTrack?.name ?: "LX Music Me",
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                fontWeight = FontWeight.SemiBold
                            )
                            Text(
                                text = if (currentLyric.isNotEmpty()) currentLyric else (currentTrack?.singer ?: "选择歌曲开始播放"),
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.primary
                            )
                        }
                        IconButton(onClick = { vm.playPrevious() }) {
                            Icon(Icons.Default.SkipPrevious, contentDescription = "上一首")
                        }
                        IconButton(onClick = { vm.togglePlayPause() }) {
                            Icon(
                                if (isPlaying) Icons.Default.PauseCircle else Icons.Default.PlayCircle,
                                contentDescription = "播放/暂停",
                                tint = MaterialTheme.colorScheme.primary
                            )
                        }
                        IconButton(onClick = { vm.playNext() }) {
                            Icon(Icons.Default.SkipNext, contentDescription = "下一首")
                        }
                    }
                }

                NavigationBar {
                    NavigationBarItem(selected = tab == 0, onClick = { tab = 0 }, icon = { Icon(Icons.Default.Search, null) }, label = { Text("搜索") })
                    NavigationBarItem(selected = tab == 1, onClick = { tab = 1 }, icon = { Icon(Icons.Default.BarChart, null) }, label = { Text("榜单") })
                    NavigationBarItem(selected = tab == 2, onClick = { tab = 2 }, icon = { Icon(Icons.Default.QueueMusic, null) }, label = { Text("歌单") })
                    NavigationBarItem(selected = tab == 3, onClick = { tab = 3 }, icon = { Icon(Icons.Default.Settings, null) }, label = { Text("设置") })
                }
            }
        }
    ) { padding ->
        Box(modifier = Modifier.padding(padding).fillMaxSize()) {
            when (tab) {
                0 -> SearchTab(vm)
                1 -> LeaderboardTab(vm)
                2 -> PlaylistTab(vm)
                3 -> SettingsTab(vm)
            }
        }
    }
}

@Composable
private fun SearchTab(vm: MusicViewModel) {
    var keyword by remember { mutableStateOf("") }
    val tracks by vm.searchTracks.collectAsState()

    Column(modifier = Modifier.fillMaxSize().padding(12.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedTextField(
                value = keyword,
                onValueChange = { keyword = it },
                placeholder = { Text("搜索歌曲、歌手...") },
                singleLine = true,
                modifier = Modifier.weight(1f)
            )
            Button(onClick = { vm.search("all", keyword) }) { Text("搜索") }
        }
        Spacer(Modifier.height(8.dp))
        LazyColumn(modifier = Modifier.fillMaxSize()) {
            itemsIndexed(tracks) { idx, track ->
                TrackListRow(idx + 1, track) { vm.playTrack(track, tracks) }
            }
        }
    }
}

@Composable
private fun LeaderboardTab(vm: MusicViewModel) {
    val tracks by vm.boardTracks.collectAsState()
    var src by remember { mutableStateOf("wy") }

    Column(modifier = Modifier.fillMaxSize().padding(12.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf("wy" to "网易", "tx" to "QQ", "kw" to "酷我", "kg" to "酷狗").forEach { (id, name) ->
                FilterChip(
                    selected = src == id,
                    onClick = {
                        src = id
                        vm.loadLeaderboard(id)
                    },
                    label = { Text(name) }
                )
            }
        }
        Spacer(Modifier.height(8.dp))
        LazyColumn(modifier = Modifier.fillMaxSize()) {
            itemsIndexed(tracks) { idx, track ->
                TrackListRow(idx + 1, track) { vm.playTrack(track, tracks) }
            }
        }
    }
}

@Composable
private fun PlaylistTab(vm: MusicViewModel) {
    val playlists by vm.playlists.collectAsState()
    val tracks by vm.playlistTracks.collectAsState()
    var selectedId by remember { mutableStateOf("default") }

    Column(modifier = Modifier.fillMaxSize().padding(12.dp)) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            playlists.take(5).forEach { pl ->
                FilterChip(
                    selected = selectedId == pl.id,
                    onClick = {
                        selectedId = pl.id
                        vm.loadPlaylistTracks(pl.id)
                    },
                    label = { Text("${pl.name} (${pl.track_count})") }
                )
            }
        }
        Spacer(Modifier.height(8.dp))
        LazyColumn(modifier = Modifier.fillMaxSize()) {
            itemsIndexed(tracks) { idx, track ->
                TrackListRow(idx + 1, track) { vm.playTrack(track, tracks) }
            }
        }
    }
}

@Composable
private fun SettingsTab(vm: MusicViewModel) {
    val ctx = LocalContext.current
    val apis by vm.userApis.collectAsState()
    var webdavUrl by remember { mutableStateOf("") }
    var webdavUser by remember { mutableStateOf("") }
    var webdavPass by remember { mutableStateOf("") }

    val scriptPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        uri ?: return@rememberLauncherForActivityResult
        ctx.contentResolver.openInputStream(uri)?.bufferedReader()?.use { reader ->
            vm.importUserApiScript(reader.readText())
        }
    }

    LazyColumn(
        modifier = Modifier.fillMaxSize().padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            Text("自定义音源 (LX Music v2)", style = MaterialTheme.typography.titleMedium)
            Spacer(Modifier.height(6.dp))
            Button(onClick = { scriptPicker.launch(arrayOf("*/*")) }) {
                Text("导入本地 .js 音源脚本")
            }
        }
        itemsIndexed(apis) { _, api ->
            ListItem(
                headlineContent = { Text(api.name) },
                supportingContent = { Text("v${api.version} · ${api.description}") },
                trailingContent = {
                    if (api.enabled) {
                        Text("已启用", color = MaterialTheme.colorScheme.primary)
                    } else {
                        TextButton(onClick = { vm.activateUserApi(api.id) }) { Text("启用") }
                    }
                }
            )
        }
        item {
            HorizontalDivider()
            Spacer(Modifier.height(8.dp))
            Text("WebDAV 全量备份与恢复", style = MaterialTheme.typography.titleMedium)
            Spacer(Modifier.height(8.dp))
            OutlinedTextField(value = webdavUrl, onValueChange = { webdavUrl = it }, placeholder = { Text("https://.../backup.json") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(6.dp))
            OutlinedTextField(value = webdavUser, onValueChange = { webdavUser = it }, placeholder = { Text("用户名") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(6.dp))
            OutlinedTextField(value = webdavPass, onValueChange = { webdavPass = it }, placeholder = { Text("应用密码") }, modifier = Modifier.fillMaxWidth())
            Spacer(Modifier.height(8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Button(onClick = { vm.backupWebDav(webdavUrl, webdavUser, webdavPass) }) { Text("备份") }
                OutlinedButton(onClick = { vm.restoreWebDav(webdavUrl, webdavUser, webdavPass) }) { Text("恢复") }
            }
        }
    }
}

@Composable
private fun TrackListRow(index: Int, track: MusicTrack, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onClick() }
            .padding(vertical = 10.dp, horizontal = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text("$index", modifier = Modifier.width(32.dp), style = MaterialTheme.typography.bodySmall, color = Color.Gray)
        Column(modifier = Modifier.weight(1f)) {
            Text(track.name, maxLines = 1, overflow = TextOverflow.Ellipsis, fontWeight = FontWeight.Medium)
            Text("${track.singer} · ${track.source.uppercase()}", maxLines = 1, overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.bodySmall, color = Color.Gray)
        }
        Text(track.interval ?: "", style = MaterialTheme.typography.bodySmall, color = Color.Gray)
    }
}
