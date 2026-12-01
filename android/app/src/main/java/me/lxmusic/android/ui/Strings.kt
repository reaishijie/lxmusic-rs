package me.lxmusic.android.ui

import androidx.compose.runtime.staticCompositionLocalOf
import java.util.Locale

data class AppStrings(
    val navDiscover: String,
    val navSearch: String,
    val navLibrary: String,
    val navSettings: String,
    val charts: String,
    val playlistsSquare: String,
    val playAll: String,
    val searchPlaceholder: String,
    val searchHistory: String,
    val hotSearch: String,
    val clear: String,
    val myFavorites: String,
    val recentPlays: String,
    val downloads: String,
    val newPlaylist: String,
    val onlineImport: String,
    val settingsTitle: String,
    val languageSection: String,
    val appearanceSection: String,
    val qualitySection: String,
    val userApiSection: String,
    val proxySection: String,
    val backupSection: String,
    val syncCacheSection: String,
    val directMode: String,
    val proxyActive: String,
    val save: String,
    val clearProxy: String,
    val syncNow: String,
    val clearCache: String,
    val coverTab: String,
    val lyricTab: String,
    val lyricSync: String,
    val noLyrics: String,
    val miniPlayerSubtitle: String,
)

val StringsZhHans = AppStrings(
    navDiscover = "发现",
    navSearch = "搜索",
    navLibrary = "音乐库",
    navSettings = "设置",
    charts = "排行榜",
    playlistsSquare = "歌单广场",
    playAll = "播放全部",
    searchPlaceholder = "搜索歌曲、歌手、专辑...",
    searchHistory = "搜索历史",
    hotSearch = "热搜榜",
    clear = "清空",
    myFavorites = "我的收藏",
    recentPlays = "最近播放",
    downloads = "下载管理",
    newPlaylist = "新建",
    onlineImport = "在线导入",
    settingsTitle = "设置",
    languageSection = "语言 / Language",
    appearanceSection = "外观与主题",
    qualitySection = "音质与播放",
    userApiSection = "自定义音源 (LX Music v2)",
    proxySection = "网络与代理",
    backupSection = "全量备份与恢复",
    syncCacheSection = "数据同步与缓存",
    directMode = "当前：直连模式",
    proxyActive = "当前已配置代理",
    save = "保存",
    clearProxy = "清除代理(直连)",
    syncNow = "保存并同步",
    clearCache = "清理缓存",
    coverTab = "封面",
    lyricTab = "歌词",
    lyricSync = "歌词同步",
    noLyrics = "暂无歌词",
    miniPlayerSubtitle = "探索音乐，畅听无损",
)

val StringsZhHant = AppStrings(
    navDiscover = "發現",
    navSearch = "搜尋",
    navLibrary = "音樂庫",
    navSettings = "設定",
    charts = "排行榜",
    playlistsSquare = "歌單廣場",
    playAll = "播放全部",
    searchPlaceholder = "搜尋歌曲、歌手、專輯...",
    searchHistory = "搜尋紀錄",
    hotSearch = "熱搜榜",
    clear = "清空",
    myFavorites = "我的收藏",
    recentPlays = "最近播放",
    downloads = "下載管理",
    newPlaylist = "新增",
    onlineImport = "線上匯入",
    settingsTitle = "設定",
    languageSection = "語言 / Language",
    appearanceSection = "外觀與主題",
    qualitySection = "音質與播放",
    userApiSection = "自訂音源 (LX Music v2)",
    proxySection = "網路與代理",
    backupSection = "全量備份與還原",
    syncCacheSection = "資料同步與快取",
    directMode = "目前：直連模式",
    proxyActive = "目前已設定代理",
    save = "儲存",
    clearProxy = "清除代理(直連)",
    syncNow = "儲存並同步",
    clearCache = "清理快取",
    coverTab = "封面",
    lyricTab = "歌詞",
    lyricSync = "歌詞同步",
    noLyrics = "暫無歌詞",
    miniPlayerSubtitle = "探索音樂，暢聽無損",
)

val StringsEn = AppStrings(
    navDiscover = "Discover",
    navSearch = "Search",
    navLibrary = "Library",
    navSettings = "Settings",
    charts = "Charts",
    playlistsSquare = "Playlists",
    playAll = "Play All",
    searchPlaceholder = "Search songs, artists, albums...",
    searchHistory = "Recent",
    hotSearch = "Trending",
    clear = "Clear",
    myFavorites = "Favorites",
    recentPlays = "Recent",
    downloads = "Downloads",
    newPlaylist = "New",
    onlineImport = "Import",
    settingsTitle = "Settings",
    languageSection = "Language",
    appearanceSection = "Appearance & Theme",
    qualitySection = "Audio & Playback",
    userApiSection = "Custom Sources (LX Music v2)",
    proxySection = "Network & Proxy",
    backupSection = "Full Backup & Restore",
    syncCacheSection = "Sync & Cache",
    directMode = "Mode: Direct",
    proxyActive = "Proxy Active",
    save = "Save",
    clearProxy = "Clear (Direct)",
    syncNow = "Save & Sync",
    clearCache = "Clear Cache",
    coverTab = "Cover",
    lyricTab = "Lyrics",
    lyricSync = "Lyric Sync",
    noLyrics = "No Lyrics",
    miniPlayerSubtitle = "Discover lossless music",
)

val LANGUAGE_OPTIONS = listOf(
    "system" to "跟随系统 / System",
    "zh-Hans" to "简体中文",
    "zh-Hant" to "繁體中文",
    "en" to "English",
)

fun stringsForLanguage(code: String?): AppStrings {
    val resolved = when (code) {
        "zh-Hans" -> "zh-Hans"
        "zh-Hant" -> "zh-Hant"
        "en" -> "en"
        else -> {
            val tag = Locale.getDefault().toLanguageTag().lowercase()
            when {
                tag.startsWith("zh-hant") || tag.contains("tw") || tag.contains("hk") || tag.contains("mo") -> "zh-Hant"
                tag.startsWith("zh") -> "zh-Hans"
                else -> "en"
            }
        }
    }
    return when (resolved) {
        "zh-Hant" -> StringsZhHant
        "en" -> StringsEn
        else -> StringsZhHans
    }
}

val LocalStrings = staticCompositionLocalOf { StringsZhHans }
