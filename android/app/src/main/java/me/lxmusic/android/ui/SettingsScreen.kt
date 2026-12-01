package me.lxmusic.android.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import me.lxmusic.android.*

@Composable
fun SettingsScreen(
    vm: MusicViewModel,
    appearanceMode: String,
    onChangeAppearanceMode: (String) -> Unit,
) {
    val ctx = LocalContext.current
    val settings by vm.settings.collectAsState()
    val apis by vm.userApis.collectAsState()

    var showUrlApiDialog by remember { mutableStateOf(false) }
    var backupProvider by remember { mutableIntStateOf(0) } // 0: Local, 1: WebDAV, 2: S3, 3: GoogleDrive, 4: OneDrive

    // WebDAV fields
    var webdavUrl by remember { mutableStateOf("") }
    var webdavUser by remember { mutableStateOf("") }
    var webdavPass by remember { mutableStateOf("") }

    // S3 fields
    var s3Endpoint by remember { mutableStateOf("") }
    var s3Region by remember { mutableStateOf("auto") }
    var s3Bucket by remember { mutableStateOf("") }
    var s3Key by remember { mutableStateOf("lx-music-me-backup.json") }
    var s3Access by remember { mutableStateOf("") }
    var s3Secret by remember { mutableStateOf("") }

    // OAuth Drive token
    var oauthToken by remember { mutableStateOf("") }

    // Sync fields
    var syncUrl by remember(settings.sync_server_url) { mutableStateOf(settings.sync_server_url ?: "") }
    var syncCode by remember(settings.sync_auth_code) { mutableStateOf(settings.sync_auth_code ?: "") }

    // Pending export JSON for CreateDocument launcher
    var pendingExportJson by remember { mutableStateOf<String?>(null) }

    val scriptPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        uri ?: return@rememberLauncherForActivityResult
        ctx.contentResolver.openInputStream(uri)?.bufferedReader()?.use { reader ->
            vm.importUserApiScript(reader.readText())
        }
    }

    val exportBackupLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/json")
    ) { uri ->
        val content = pendingExportJson
        if (uri != null && content != null) {
            runCatching {
                ctx.contentResolver.openOutputStream(uri)?.bufferedWriter()?.use { it.write(content) }
            }.onSuccess { vm.showToast("已导出全量备份 JSON") }
                .onFailure { vm.showToast("写入文件失败: ${it.message}") }
        }
        pendingExportJson = null
    }

    val importBackupLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        uri ?: return@rememberLauncherForActivityResult
        ctx.contentResolver.openInputStream(uri)?.bufferedReader()?.use { reader ->
            vm.restoreLocalFileContent(reader.readText())
        }
    }

    LazyColumn(
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp),
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding(),
    ) {
        item {
            Text("设置", style = MaterialTheme.typography.headlineMedium)
        }

        // ==================== 1. Appearance & Theme ====================
        item {
            SettingsCard(title = "外观与主题") {
                Text("配色主题", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.height(10.dp))
                LazyRow(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    items(APP_THEMES, key = { it.id }) { theme ->
                        val selected = settings.theme_id == theme.id
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            modifier = Modifier.clickable {
                                vm.updateSettings { it.copy(theme_id = theme.id) }
                            },
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(38.dp)
                                    .clip(CircleShape)
                                    .background(theme.primary)
                                    .then(
                                        if (selected) Modifier.border(2.5.dp, MaterialTheme.colorScheme.onSurface, CircleShape)
                                        else Modifier
                                    ),
                                contentAlignment = Alignment.Center,
                            ) {
                                if (selected) {
                                    Icon(Icons.Default.Check, null, tint = Color(0xFF06130E), modifier = Modifier.size(18.dp))
                                }
                            }
                            Spacer(Modifier.height(4.dp))
                            Text(
                                text = theme.name,
                                fontSize = 11.5.sp,
                                color = if (selected) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                        }
                    }
                }

                Spacer(Modifier.height(14.dp))
                Text("显示模式", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.height(8.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    listOf("dark" to "深色", "light" to "浅色", "system" to "跟随系统").forEach { (id, label) ->
                        FilterChip(
                            selected = appearanceMode == id,
                            onClick = { onChangeAppearanceMode(id) },
                            label = { Text(label, fontSize = 13.sp) },
                            shape = CircleShape,
                        )
                    }
                }
            }
        }

        // ==================== 2. Audio Quality & Playback ====================
        item {
            SettingsCard(title = "音质与播放") {
                Text("优先音质", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.height(8.dp))
                LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(
                        listOf(
                            "128k" to "标准 128K",
                            "320k" to "高清 320K",
                            "flac" to "无损 FLAC",
                            "flac24bit" to "Hi-Res 24bit",
                        )
                    ) { (id, label) ->
                        FilterChip(
                            selected = settings.preferred_quality == id,
                            onClick = { vm.updateSettings { it.copy(preferred_quality = id) } },
                            label = { Text(label, fontSize = 12.5.sp) },
                            shape = CircleShape,
                        )
                    }
                }

                Spacer(Modifier.height(8.dp))
                SettingsToggleRow(
                    title = "自动跨平台换源",
                    subtitle = "当前源无版权或解析失败时自动匹配其他平台",
                    checked = settings.auto_switch_source,
                    onCheckedChange = { v -> vm.updateSettings { it.copy(auto_switch_source = v) } },
                )
                SettingsToggleRow(
                    title = "显示翻译歌词",
                    subtitle = "在全屏歌词页显示双语翻译",
                    checked = settings.show_translation,
                    onCheckedChange = { v -> vm.updateSettings { it.copy(show_translation = v) } },
                )
            }
        }

        // ==================== 3. Custom User APIs ====================
        item {
            SettingsCard(title = "自定义音源 (LX Music v2)") {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Button(
                        onClick = { scriptPicker.launch(arrayOf("*/*")) },
                        modifier = Modifier.weight(1f),
                    ) {
                        Icon(Icons.Default.UploadFile, null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("导入 .js 文件", fontSize = 13.sp)
                    }
                    FilledTonalButton(
                        onClick = { showUrlApiDialog = true },
                        modifier = Modifier.weight(1f),
                    ) {
                        Icon(Icons.Default.Link, null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("从链接导入", fontSize = 13.sp)
                    }
                }

                if (apis.isEmpty()) {
                    Spacer(Modifier.height(10.dp))
                    Text(
                        text = "尚未导入自定义音源，导入后即可解析无损播放链接。",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                } else {
                    Spacer(Modifier.height(10.dp))
                    apis.forEachIndexed { idx, api ->
                        if (idx > 0) HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(api.name, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Spacer(Modifier.width(6.dp))
                                    Text("v${api.version}", fontSize = 11.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                                if (api.description.isNotBlank()) {
                                    Text(
                                        text = api.description,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                            }
                            if (api.enabled) {
                                Surface(
                                    shape = CircleShape,
                                    color = MaterialTheme.colorScheme.primaryContainer,
                                ) {
                                    Text(
                                        text = "已启用",
                                        color = MaterialTheme.colorScheme.primary,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                                    )
                                }
                            } else {
                                TextButton(onClick = { vm.activateUserApi(api.id) }) { Text("启用") }
                            }
                            IconButton(onClick = { vm.deleteUserApi(api.id) }, modifier = Modifier.size(34.dp)) {
                                Icon(
                                    Icons.Default.DeleteOutline,
                                    contentDescription = "删除音源",
                                    tint = MaterialTheme.colorScheme.error,
                                    modifier = Modifier.size(18.dp),
                                )
                            }
                        }
                    }
                }
            }
        }

        // ==================== 4. Full Backup & Restore ====================
        item {
            SettingsCard(title = "全量备份与恢复") {
                Text(
                    text = "包含全部歌单、收藏、自定义音源、历史记录与设置",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(Modifier.height(10.dp))
                LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    itemsIndexed(listOf("本地 JSON", "WebDAV", "S3 / R2", "Google Drive", "OneDrive")) { idx, name ->
                        FilterChip(
                            selected = backupProvider == idx,
                            onClick = { backupProvider = idx },
                            label = { Text(name, fontSize = 12.5.sp) },
                            shape = CircleShape,
                        )
                    }
                }
                Spacer(Modifier.height(10.dp))

                when (backupProvider) {
                    0 -> {
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Button(
                                onClick = {
                                    vm.backupLocalFile { content ->
                                        pendingExportJson = content
                                        exportBackupLauncher.launch("lx-music-me-backup.json")
                                    }
                                },
                                modifier = Modifier.weight(1f),
                            ) { Text("导出备份 JSON") }
                            OutlinedButton(
                                onClick = { importBackupLauncher.launch(arrayOf("application/json", "*/*")) },
                                modifier = Modifier.weight(1f),
                            ) { Text("导入恢复") }
                        }
                    }
                    1 -> {
                        OutlinedTextField(
                            value = webdavUrl,
                            onValueChange = { webdavUrl = it },
                            placeholder = { Text("https://dav.jianguoyun.com/dav/LXMusicMe/backup.json") },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                        )
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(
                            value = webdavUser,
                            onValueChange = { webdavUser = it },
                            placeholder = { Text("WebDAV 用户名 / 邮箱") },
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                        )
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(
                            value = webdavPass,
                            onValueChange = { webdavPass = it },
                            placeholder = { Text("应用专用密码") },
                            visualTransformation = PasswordVisualTransformation(),
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                        )
                        Spacer(Modifier.height(10.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Button(onClick = { vm.backupWebDav(webdavUrl, webdavUser, webdavPass) }, modifier = Modifier.weight(1f)) {
                                Text("上传备份")
                            }
                            OutlinedButton(onClick = { vm.restoreWebDav(webdavUrl, webdavUser, webdavPass) }, modifier = Modifier.weight(1f)) {
                                Text("拉取恢复")
                            }
                        }
                    }
                    2 -> {
                        OutlinedTextField(value = s3Endpoint, onValueChange = { s3Endpoint = it }, placeholder = { Text("Endpoint (如 https://xxx.r2.cloudflarestorage.com)") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                        Spacer(Modifier.height(8.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            OutlinedTextField(value = s3Bucket, onValueChange = { s3Bucket = it }, placeholder = { Text("Bucket") }, singleLine = true, modifier = Modifier.weight(1f))
                            OutlinedTextField(value = s3Region, onValueChange = { s3Region = it }, placeholder = { Text("Region") }, singleLine = true, modifier = Modifier.weight(1f))
                        }
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(value = s3Key, onValueChange = { s3Key = it }, placeholder = { Text("对象路径 (lx-music-me-backup.json)") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(value = s3Access, onValueChange = { s3Access = it }, placeholder = { Text("Access Key ID") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(value = s3Secret, onValueChange = { s3Secret = it }, placeholder = { Text("Secret Access Key") }, visualTransformation = PasswordVisualTransformation(), singleLine = true, modifier = Modifier.fillMaxWidth())
                        Spacer(Modifier.height(10.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Button(onClick = { vm.backupS3(s3Endpoint, s3Region, s3Bucket, s3Key, s3Access, s3Secret) }, modifier = Modifier.weight(1f)) { Text("上传备份") }
                            OutlinedButton(onClick = { vm.restoreS3(s3Endpoint, s3Region, s3Bucket, s3Key, s3Access, s3Secret) }, modifier = Modifier.weight(1f)) { Text("拉取恢复") }
                        }
                    }
                    3, 4 -> {
                        val providerKey = if (backupProvider == 3) "google_drive" else "one_drive"
                        OutlinedTextField(
                            value = oauthToken,
                            onValueChange = { oauthToken = it },
                            placeholder = { Text("OAuth2 Bearer Access Token") },
                            visualTransformation = PasswordVisualTransformation(),
                            singleLine = true,
                            modifier = Modifier.fillMaxWidth(),
                        )
                        Spacer(Modifier.height(10.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Button(
                                onClick = {
                                    val payload = """{"provider":"$providerKey","access_token":${Json.encodeToString(oauthToken.trim())},"file_name":"lx-music-me-backup.json"}"""
                                    vm.backupToTarget(payload)
                                },
                                modifier = Modifier.weight(1f),
                            ) { Text("上传备份") }
                            OutlinedButton(
                                onClick = {
                                    val payload = """{"provider":"$providerKey","access_token":${Json.encodeToString(oauthToken.trim())},"file_name":"lx-music-me-backup.json"}"""
                                    vm.restoreFromTarget(payload)
                                },
                                modifier = Modifier.weight(1f),
                            ) { Text("拉取恢复") }
                        }
                    }
                }
            }
        }

        // ==================== 5. Sync & Cache ====================
        item {
            SettingsCard(title = "数据同步与缓存") {
                OutlinedTextField(
                    value = syncUrl,
                    onValueChange = { syncUrl = it },
                    placeholder = { Text("同步服务器地址 (如 ws://192.168.1.5:9527)") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(
                    value = syncCode,
                    onValueChange = { syncCode = it },
                    placeholder = { Text("连接码") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Button(
                        onClick = {
                            vm.updateSettings {
                                it.copy(
                                    sync_server_url = syncUrl.trim().ifBlank { null },
                                    sync_auth_code = syncCode.trim().ifBlank { null },
                                )
                            }
                            vm.runSync("merge")
                        },
                        modifier = Modifier.weight(1f),
                    ) { Text("保存并同步") }
                    OutlinedButton(
                        onClick = { vm.clearCaches() },
                        modifier = Modifier.weight(1f),
                    ) { Text("清理缓存") }
                }
            }
        }

        item { Spacer(Modifier.height(16.dp)) }
    }

    if (showUrlApiDialog) {
        var url by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { showUrlApiDialog = false },
            title = { Text("从链接导入自定义音源") },
            text = {
                OutlinedTextField(
                    value = url,
                    onValueChange = { url = it },
                    placeholder = { Text("https://.../source.js") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        if (url.isNotBlank()) {
                            vm.importUserApiFromUrl(url)
                            showUrlApiDialog = false
                        }
                    }
                ) { Text("导入") }
            },
            dismissButton = {
                TextButton(onClick = { showUrlApiDialog = false }) { Text("取消") }
            },
        )
    }
}

@Composable
private fun SettingsCard(
    title: String,
    content: @Composable ColumnScope.() -> Unit,
) {
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = MaterialTheme.colorScheme.surfaceContainer,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(modifier = Modifier.padding(16.dp)) {
            Text(title, style = MaterialTheme.typography.titleMedium)
            Spacer(Modifier.height(12.dp))
            content()
        }
    }
}

@Composable
private fun SettingsToggleRow(
    title: String,
    subtitle: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(title, fontSize = 14.5.sp, fontWeight = FontWeight.Medium)
            Text(subtitle, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Spacer(Modifier.width(12.dp))
        Switch(checked = checked, onCheckedChange = onCheckedChange)
    }
}
