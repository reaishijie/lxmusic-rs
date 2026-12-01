package me.lxmusic.android.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import me.lxmusic.android.*

@OptIn(ExperimentalLayoutApi::class)
@Composable
fun SearchScreen(
    vm: MusicViewModel,
    onTrackMore: (MusicTrack) -> Unit,
) {
    var keyword by remember { mutableStateOf("") }
    val source by vm.searchSource.collectAsState()
    val tracks by vm.searchTracks.collectAsState()
    val loading by vm.searchLoading.collectAsState()
    val hotSearch by vm.hotSearch.collectAsState()
    val history by vm.searchHistory.collectAsState()
    val currentTrack by vm.currentTrack.collectAsState()
    val lovedIds by vm.lovedIds.collectAsState()
    val keyboard = LocalSoftwareKeyboardController.current

    fun doSearch(q: String) {
        keyword = q
        keyboard?.hide()
        vm.search(q, source)
    }

    val s = LocalStrings.current
    Column(
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding(),
    ) {
        Column(modifier = Modifier.padding(horizontal = 16.dp, vertical = 10.dp)) {
            Text(s.navSearch, style = MaterialTheme.typography.headlineMedium)
            Spacer(Modifier.height(10.dp))
            OutlinedTextField(
                value = keyword,
                onValueChange = { keyword = it },
                placeholder = { Text(s.searchPlaceholder) },
                singleLine = true,
                shape = CircleShape,
                leadingIcon = {
                    Icon(
                        Icons.Default.Search,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                },
                trailingIcon = {
                    if (keyword.isNotEmpty()) {
                        IconButton(onClick = { keyword = "" }) {
                            Icon(Icons.Default.Close, contentDescription = "清空")
                        }
                    }
                },
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = KeyboardActions(onSearch = { doSearch(keyword) }),
                colors = OutlinedTextFieldDefaults.colors(
                    unfocusedContainerColor = MaterialTheme.colorScheme.surfaceContainer,
                    focusedContainerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                    unfocusedBorderColor = Color.Transparent,
                    focusedBorderColor = MaterialTheme.colorScheme.primary.copy(alpha = 0.65f),
                ),
                modifier = Modifier.fillMaxWidth(),
            )
        }

        // Borderless source pills
        LazyRow(
            contentPadding = PaddingValues(horizontal = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            items(SEARCH_SOURCES) { (id, name) ->
                ModernPillChip(
                    label = name,
                    selected = source == id,
                    onClick = {
                        vm.setSearchSource(id)
                        if (keyword.isNotBlank()) vm.search(keyword, id)
                    },
                )
            }
        }

        Spacer(Modifier.height(10.dp))

        if (loading) {
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(strokeWidth = 2.5.dp)
            }
        } else if (tracks.isEmpty()) {
            LazyColumn(
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 6.dp),
                verticalArrangement = Arrangement.spacedBy(18.dp),
                modifier = Modifier.fillMaxSize(),
            ) {
                if (history.isNotEmpty()) {
                    item {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Text("搜索历史", style = MaterialTheme.typography.titleMedium)
                            TextButton(onClick = { vm.clearSearchHistory() }) {
                                Text("清空", fontSize = 12.5.sp)
                            }
                        }
                        Spacer(Modifier.height(4.dp))
                        FlowRow(
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            history.forEach { item ->
                                Surface(
                                    shape = CircleShape,
                                    color = MaterialTheme.colorScheme.surfaceContainer,
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .clickable { doSearch(item) },
                                ) {
                                    Text(
                                        text = item,
                                        fontSize = 13.sp,
                                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 7.dp),
                                    )
                                }
                            }
                        }
                    }
                }

                if (hotSearch.isNotEmpty()) {
                    item {
                        Surface(
                            shape = RoundedCornerShape(18.dp),
                            color = MaterialTheme.colorScheme.surfaceContainer,
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            Column(modifier = Modifier.padding(16.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(
                                        Icons.Default.LocalFireDepartment,
                                        contentDescription = null,
                                        tint = Color(0xFFFF6B4A),
                                        modifier = Modifier.size(20.dp),
                                    )
                                    Spacer(Modifier.width(6.dp))
                                    Text("热搜榜", style = MaterialTheme.typography.titleMedium)
                                }
                                Spacer(Modifier.height(12.dp))
                                val pairs = hotSearch.take(16).chunked(2)
                                pairs.forEachIndexed { rowIdx, pair ->
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        horizontalArrangement = Arrangement.spacedBy(12.dp),
                                    ) {
                                        pair.forEachIndexed { colIdx, tag ->
                                            val rank = rowIdx * 2 + colIdx + 1
                                            val rankColor = when (rank) {
                                                1 -> Color(0xFFFF5252)
                                                2 -> Color(0xFFFF8A4C)
                                                3 -> Color(0xFFFFB800)
                                                else -> MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.7f)
                                            }
                                            Row(
                                                modifier = Modifier
                                                    .weight(1f)
                                                    .clip(RoundedCornerShape(10.dp))
                                                    .clickable { doSearch(tag) }
                                                    .padding(vertical = 8.dp, horizontal = 4.dp),
                                                verticalAlignment = Alignment.CenterVertically,
                                            ) {
                                                Text(
                                                    text = "$rank",
                                                    fontSize = 13.sp,
                                                    fontWeight = if (rank <= 3) FontWeight.ExtraBold else FontWeight.Medium,
                                                    color = rankColor,
                                                    modifier = Modifier.width(22.dp),
                                                )
                                                Text(
                                                    text = tag,
                                                    fontSize = 14.sp,
                                                    fontWeight = if (rank <= 3) FontWeight.SemiBold else FontWeight.Normal,
                                                    maxLines = 1,
                                                    overflow = TextOverflow.Ellipsis,
                                                )
                                            }
                                        }
                                        if (pair.size == 1) Spacer(Modifier.weight(1f))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        } else {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Text(
                    text = "找到 ${tracks.size} 首歌曲",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                FilledTonalButton(
                    onClick = { vm.playAll(tracks) },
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
                itemsIndexed(tracks, key = { idx, t -> "${t.id}_$idx" }) { idx, track ->
                    TrackRow(
                        track = track,
                        index = idx + 1,
                        isActive = currentTrack?.id == track.id,
                        isLoved = lovedIds.contains(track.id),
                        onClick = { vm.playTrack(track, tracks) },
                        onMoreClick = { onTrackMore(track) },
                    )
                }
            }
        }
    }
}
