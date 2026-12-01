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
import androidx.compose.ui.graphics.vector.ImageVector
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

    // Proxy field
    var proxyInput by remember(settings.proxy_url) { mutableStateOf(settings.proxy_url ?: "") }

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

    val s = LocalStrings.current
    val currentLang = settings.extra["app.language"] ?: "system"

    LazyColumn(
        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
        modifier = Modifier
            .fillMaxSize()
            .statusBarsPadding(),
    ) {
        item {
            Text(s.settingsTitle, style = MaterialTheme.typography.headlineMedium)
        }

        // ==================== 0. Language ====================
        item {
            SettingsCard(
                icon = Icons.Default.Language,
                iconColor = Color(0xFF56C2FF),
                title = s.languageSection,
            ) {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(LANGUAGE_OPTIONS) { (code, label) ->
                        ModernPillChip(
                            label = label,
                            selected = currentLang == code,
                            onClick = {
                                vm.updateSettings {
                                    it.copy(extra = it.extra + ("app.language" to code))
                                }
                            },
                        )
                    }
                }
            }
        }

        // ==================== 1. Appearance & Theme ====================
        item {
            SettingsCard(
                icon = Icons.Default.Palette,
                iconColor = Color(0xFF9B7BFF),
                title = s.appearanceSection,
            ) {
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
                        ModernPillChip(
                            label = label,
                            selected = appearanceMode == id,
                            onClick = { onChangeAppearanceMode(id) },
                        )
                    }
                }
            }
        }

        // ==================== 2. Audio Quality & Playback ====================
        item {
            SettingsCard(
                icon = Icons.Default.GraphicEq,
                iconColor = Color(0xFF22C58B),
                title = s.qualitySection,
            ) {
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
                        ModernPillChip(
                            label = label,
                            selected = settings.preferred_quality == id,
                            onClick = { vm.updateSettings { it.copy(preferred_quality = id) } },
                        )
                    }
                }

                Spacer(Modifier.height(10.dp))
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
            SettingsCard(
                icon = Icons.Default.Extension,
                iconColor = Color(0xFF3B9EFF),
                title = s.userApiSection,
            ) {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Button(
                        onClick = { scriptPicker.launch(arrayOf("*/*")) },
                        shape = CircleShape,
                        modifier = Modifier.weight(1f),
                    ) {
                        Icon(Icons.Default.UploadFile, null, modifier = Modifier.size(17.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("导入 .js", fontSize = 13.sp)
                    }
                    FilledTonalButton(
                        onClick = { showUrlApiDialog = true },
                        shape = CircleShape,
                        modifier = Modifier.weight(1f),
                    ) {
                        Icon(Icons.Default.Link, null, modifier = Modifier.size(17.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("链接导入", fontSize = 13.sp)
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
                        if (idx > 0) HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.5f))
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

        // ==================== 4. Network & Proxy ====================
        item {
            val activeProxy = settings.proxy_url?.takeIf { it.isNotBlank() }
            SettingsCard(
                icon = Icons.Default.Public,
                iconColor = Color(0xFFFF8A4C),
                title = s.proxySection,
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Surface(
                        shape = CircleShape,
                        color = if (activeProxy == null) MaterialTheme.colorScheme.primaryContainer
                        else MaterialTheme.colorScheme.errorContainer,
                    ) {
                        Text(
                            text = if (activeProxy == null) "当前：直连模式" else "当前已配置代理",
                            color = if (activeProxy == null) MaterialTheme.colorScheme.primary
                            else MaterialTheme.colorScheme.onErrorContainer,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp),
                        )
                    }
                }
                Spacer(Modifier.height(8.dp))
                Text(
                    text = "留空即为直连（不走代理）。若从桌面端恢复备份时带入了本地代理地址，请点击「清除代理」。",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(Modifier.height(10.dp))
                OutlinedTextField(
                    value = proxyInput,
                    onValueChange = { proxyInput = it },
                    placeholder = { Text("留空直连，或填 http://127.0.0.1:7890") },
                    singleLine = true,
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.fillMaxWidth(),
                )
                Spacer(Modifier.height(10.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Button(
                        onClick = {
                            val trimmed = proxyInput.trim().ifBlank { null }
                            vm.updateSettings { it.copy(proxy_url = trimmed) }
                            vm.showToast(if (trimmed == null) "已切换为直连模式" else "已保存代理设置")
                        },
                        shape = CircleShape,
                        modifier = Modifier.weight(1f),
                    ) { Text("保存") }
                    OutlinedButton(
                        onClick = {
                            proxyInput = ""
                            vm.updateSettings { it.copy(proxy_url = null) }
                            vm.showToast("已清除代理，当前为直连模式")
                        },
                        shape = CircleShape,
                        modifier = Modifier.weight(1f),
                    ) { Text("清除代理(直连)") }
                }
            }
        }

        // ==================== 5. Full Backup & Restore ====================
        item {
            SettingsCard(
                icon = Icons.Default.CloudSync,
                iconColor = Color(0xFFFF6B9D),
                title = s.backupSection,
            ) {
                Text(
                    text = "包含全部歌单、收藏、自定义音源、历史记录与设置",
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
                Spacer(Modifier.height(10.dp))
                LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    itemsIndexed(listOf("本地 JSON", "WebDAV", "S3 / R2", "Google Drive", "OneDrive")) { idx, name ->
                        ModernPillChip(
                            label = name,
                            selected = backupProvider == idx,
                            onClick = { backupProvider = idx },
                        )
                    }
                }
                Spacer(Modifier.height(12.dp))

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
                                shape = CircleShape,
                                modifier = Modifier.weight(1f),
                            ) { Text("导出 JSON") }
                            OutlinedButton(
                                onClick = { importBackupLauncher.launch(arrayOf("application/json", "*/*")) },
                                shape = CircleShape,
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
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth(),
                        )
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(
                            value = webdavUser,
                            onValueChange = { webdavUser = it },
                            placeholder = { Text("WebDAV 用户名 / 邮箱") },
                            singleLine = true,
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth(),
                        )
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(
                            value = webdavPass,
                            onValueChange = { webdavPass = it },
                            placeholder = { Text("应用专用密码") },
                            visualTransformation = PasswordVisualTransformation(),
                            singleLine = true,
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth(),
                        )
                        Spacer(Modifier.height(10.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Button(
                                onClick = { vm.backupWebDav(webdavUrl, webdavUser, webdavPass) },
                                shape = CircleShape,
                                modifier = Modifier.weight(1f),
                            ) { Text("上传备份") }
                            OutlinedButton(
                                onClick = { vm.restoreWebDav(webdavUrl, webdavUser, webdavPass) },
                                shape = CircleShape,
                                modifier = Modifier.weight(1f),
                            ) { Text("拉取恢复") }
                        }
                    }
                    2 -> {
                        OutlinedTextField(value = s3Endpoint, onValueChange = { s3Endpoint = it }, placeholder = { Text("Endpoint (如 https://xxx.r2.cloudflarestorage.com)") }, singleLine = true, shape = RoundedCornerShape(12.dp), modifier = Modifier.fillMaxWidth())
                        Spacer(Modifier.height(8.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            OutlinedTextField(value = s3Bucket, onValueChange = { s3Bucket = it }, placeholder = { Text("Bucket") }, singleLine = true, shape = RoundedCornerShape(12.dp), modifier = Modifier.weight(1f))
                            OutlinedTextField(value = s3Region, onValueChange = { s3Region = it }, placeholder = { Text("Region") }, singleLine = true, shape = RoundedCornerShape(12.dp), modifier = Modifier.weight(1f))
                        }
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(value = s3Key, onValueChange = { s3Key = it }, placeholder = { Text("对象路径 (lx-music-me-backup.json)") }, singleLine = true, shape = RoundedCornerShape(12.dp), modifier = Modifier.fillMaxWidth())
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(value = s3Access, onValueChange = { s3Access = it }, placeholder = { Text("Access Key ID") }, singleLine = true, shape = RoundedCornerShape(12.dp), modifier = Modifier.fillMaxWidth())
                        Spacer(Modifier.height(8.dp))
                        OutlinedTextField(value = s3Secret, onValueChange = { s3Secret = it }, placeholder = { Text("Secret Access Key") }, visualTransformation = PasswordVisualTransformation(), singleLine = true, shape = RoundedCornerShape(12.dp), modifier = Modifier.fillMaxWidth())
                        Spacer(Modifier.height(10.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Button(onClick = { vm.backupS3(s3Endpoint, s3Region, s3Bucket, s3Key, s3Access, s3Secret) }, shape = CircleShape, modifier = Modifier.weight(1f)) { Text("上传备份") }
                            OutlinedButton(onClick = { vm.restoreS3(s3Endpoint, s3Region, s3Bucket, s3Key, s3Access, s3Secret) }, shape = CircleShape, modifier = Modifier.weight(1f)) { Text("拉取恢复") }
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
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth(),
                        )
                        Spacer(Modifier.height(10.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Button(
                                onClick = {
                                    val payload = """{"provider":"$providerKey","access_token":${Json.encodeToString(oauthToken.trim())},"file_name":"lx-music-me-backup.json"}"""
                                    vm.backupToTarget(payload)
                                },
                                shape = CircleShape,
                                modifier = Modifier.weight(1f),
                            ) { Text("上传备份") }
                            OutlinedButton(
                                onClick = {
                                    val payload = """{"provider":"$providerKey","access_token":${Json.encodeToString(oauthToken.trim())},"file_name":"lx-music-me-backup.json"}"""
                                    vm.restoreFromTarget(payload)
                                },
                                shape = CircleShape,
                                modifier = Modifier.weight(1f),
                            ) { Text("拉取恢复") }
                        }
                    }
                }
            }
        }

        // ==================== 6. Sync & Cache ====================
        item {
            SettingsCard(
                icon = Icons.Default.Sync,
                iconColor = Color(0xFF34D399),
                title = s.syncCacheSection,
            ) {
                OutlinedTextField(
                    value = syncUrl,
                    onValueChange = { syncUrl = it },
                    placeholder = { Text("同步服务器地址 (如 ws://192.168.1.5:9527)") },
                    singleLine = true,
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.fillMaxWidth(),
                )
                Spacer(Modifier.height(8.dp))
                OutlinedTextField(
                    value = syncCode,
                    onValueChange = { syncCode = it },
                    placeholder = { Text("连接码") },
                    singleLine = true,
                    shape = RoundedCornerShape(12.dp),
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
                        shape = CircleShape,
                        modifier = Modifier.weight(1f),
                    ) { Text("保存并同步") }
                    OutlinedButton(
                        onClick = { vm.clearCaches() },
                        shape = CircleShape,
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
                    shape = RoundedCornerShape(12.dp),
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
    icon: ImageVector,
    iconColor: Color,
    title: String,
    content: @Composable ColumnScope.() -> Unit,
) {
    Surface(
        shape = RoundedCornerShape(18.dp),
        color = MaterialTheme.colorScheme.surfaceContainer,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Column(modifier = Modifier.padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier
                        .size(32.dp)
                        .clip(RoundedCornerShape(9.dp))
                        .background(iconColor.copy(alpha = 0.16f)),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(icon, contentDescription = null, tint = iconColor, modifier = Modifier.size(18.dp))
                }
                Spacer(Modifier.width(10.dp))
                Text(title, style = MaterialTheme.typography.titleMedium)
            }
            Spacer(Modifier.height(14.dp))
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
