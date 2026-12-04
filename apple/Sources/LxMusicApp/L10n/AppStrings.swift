import Foundation

public enum AppLanguage: String, CaseIterable, Identifiable, Codable {
    case system = "system"
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"
    case en = "en"

    public var id: String { rawValue }

    public var nativeDisplayName: String {
        switch self {
        case .system: return "跟随系统 / System"
        case .zhHans: return "简体中文"
        case .zhHant: return "繁體中文"
        case .en: return "English"
        }
    }

    public var resolved: AppLanguage {
        guard self == .system else { return self }
        let pref = Locale.preferredLanguages.first?.lowercased() ?? "zh-hans"
        if pref.hasPrefix("zh-hant") || pref.contains("tw") || pref.contains("hk") || pref.contains("mo") {
            return .zhHant
        } else if pref.hasPrefix("zh") {
            return .zhHans
        } else {
            return .en
        }
    }
}

public struct AppStrings: Sendable {
    // Navigation
    public let navSearch: String
    public let navLeaderboard: String
    public let navSongList: String
    public let navMyPlaylists: String
    public let navDownloads: String
    public let navSettings: String

    // Common
    public let play: String
    public let pause: String
    public let playAll: String
    public let refresh: String
    public let cancel: String
    public let save: String
    public let apply: String
    public let delete: String
    public let remove: String
    public let retry: String
    public let create: String
    public let importBtn: String
    public let clear: String
    public let reset: String
    public let close: String
    public let noLyrics: String
    public let unknownArtist: String
    public let selectTrackHint: String

    // Sources
    public let sourceAll: String
    public let sourceAuto: String
    public let sourceWy: String
    public let sourceTx: String
    public let sourceKw: String
    public let sourceKg: String
    public let sourceMg: String
    public let sourceLocal: String

    // Search
    public let searchPlaceholder: String
    public let searchAction: String
    public let hotSearch: String
    public let searchHistory: String
    public let noSearchResults: String

    // Leaderboard & SongList
    public let allHot: String
    public let collectPlaylist: String

    // Playlists
    public let newPlaylist: String
    public let playlistName: String
    public let importOnlinePlaylist: String
    public let importOnlineDesc: String
    public let importOnlinePlaceholder: String
    public let startImport: String
    public let sourcePlatform: String
    public let importLocalFolder: String
    public let recentPlays: String
    public let deletePlaylist: String
    public let emptyPlaylist: String

    // Downloads
    public let downloadsSubtitle: String
    public let inProgress: String
    public let downloaded: String
    public let noDownloads: String
    public let noDownloadsHint: String
    public let revealInFinder: String
    public let deleteDownloadRecord: String

    // Song Row & Player
    public let playNow: String
    public let addToPlaylist: String
    public let downloadQuality: String
    public let removeFromPlaylist: String
    public let dislikeTrack: String
    public let moreActions: String
    public let favorite: String
    public let unfavorite: String
    public let playQueue: String
    public let clearQueue: String
    public let desktopLyric: String
    public let lyricSync: String
    public let lyricOffsetTitle: String
    public let lyricStyleTitle: String
    public let sleepTimer: String
    public let sleepTimerOff: String
    public let sleepTimerAfterTrack: String
    public let sleepTimerFinishCurrent: String
    public let sleepTimerCustomMinutes: String
    public let sleepTimerMinutesUnit: String
    public let sleepTimerRemaining: String
    public let sleepTimerTriggeredToast: String
    public let sleepTimerSetToast: String
    public let sleepTimerCancelledToast: String
    public let sleepTimerAfterTrackToast: String
    public let coverTab: String
    public let lyricsTab: String

    // Tooltips & Controls
    public let playModeListLoop: String
    public let playModeSingleLoop: String
    public let playModeShuffle: String
    public let playModeOrder: String
    public let previousTrack: String
    public let nextTrack: String
    public let openNowPlaying: String
    public let closeNowPlaying: String
    public let volume: String
    public let switchQuality: String
    public let playbackSpeed: String
    public let toggleTranslation: String
    public let toggleRomaji: String
    public let lyricDelay: String
    public let lyricAdvance: String
    public let lyricOffsetReset: String
    public let decreaseFontSize: String
    public let increaseFontSize: String
    public let snapToTop: String
    public let pinTop: String
    public let unpinTop: String
    public let lockDesktopLyric: String
    public let lyricStyleSettings: String
    public let clearSearch: String
    public let deleteUserApi: String
    public let dragToReorderPlaylist: String
    public let showSecret: String
    public let hideSecret: String

    // Additional UI & Menu & Settings & Backup
    public let notPlaying: String
    public let searchingAllSources: String
    public let loadMore: String
    public let leaderboardCategories: String
    public let loadingLeaderboard: String
    public let loadingPlaylists: String
    public let trackCountUnit: String
    public let sortLabel: String
    public let sortHot: String
    public let sortNew: String
    public let playlistCreator: String
    public let noPlayHistory: String
    public let emptyPlaylistHint: String
    public let qualityLabel: String
    public let lyricBadgeShort: String
    public let transBadgeShort: String
    public let romajiBadgeShort: String
    public let menuPlaybackControl: String
    public let menuShowMainWindow: String
    public let menuLockDesktopLyric: String
    public let menuUnlockDesktopLyric: String
    public let menuQuitApp: String
    public let legacyChooseDir: String
    public let legacyOneClickImport: String
    public let legacyDetectedDir: String
    public let legacyNotDetectedDir: String
    public let legacyReadOnlyNote: String
    public let legacyMobileNote: String
    public let userApiQuickJsDesc: String
    public let userApiEmptyHint: String
    public let userApiSupportedSources: String
    public let userApiUrlImportTitle: String
    public let userApiUrlPlaceholder: String
    public let appIconRealtimeDesc: String
    public let backupSectionTitle: String
    public let backupSummaryDesc: String
    public let backupSaveConfig: String
    public let backupSyncing: String
    public let backupRestoreBtn: String
    public let backupNowBtn: String
    public let backupLocalTab: String
    public let backupS3Tab: String
    public let backupLocalSubtitle: String
    public let backupICloudSubtitle: String
    public let backupWebDAVSubtitle: String
    public let backupS3Subtitle: String
    public let backupGDriveSubtitle: String
    public let backupOneDriveSubtitle: String
    public let backupLocalHint: String
    public let backupICloudConnected: String
    public let backupICloudMissing: String
    public let backupFileNameLabel: String
    public let backupServerUrlLabel: String
    public let backupUsernameLabel: String
    public let backupUsernamePlaceholder: String
    public let backupPasswordLabel: String
    public let backupPasswordPlaceholder: String
    public let backupBucketPlaceholder: String
    public let backupObjectKeyLabel: String
    public let backupPathStyleLabel: String
    public let backupPathStyleToggle: String
    public let backupRegionPlaceholder: String

    // Settings
    public let languageSection: String
    public let languageLabel: String
    public let appearanceSection: String
    public let themeColor: String
    public let appIcon: String
    public let playbackSection: String
    public let preferredQuality: String
    public let autoSwitchSource: String
    public let showTranslation: String
    public let showRomaji: String
    public let userApiHeader: String
    public let userApiSection: String
    public let importLocalJs: String
    public let importFromUrl: String
    public let enabledBadge: String
    public let enableBtn: String
    public let desktopLyricSection: String
    public let alwaysOnTop: String
    public let lockLyric: String
    public let fontSize: String
    public let fontStyle: String
    public let lyricColor: String
    public let transColor: String
    public let bgOpacity: String
    public let textOpacity: String
    public let openDesktopLyric: String
    public let closeDesktopLyric: String
    public let downloadSection: String
    public let downloadDir: String
    public let downloadDirPlaceholder: String
    public let fileNameTemplate: String
    public let writeMetadataTags: String
    public let embedLyric: String
    public let proxySection: String
    public let currentMode: String
    public let directMode: String
    public let proxyEnabled: String
    public let proxyAddress: String
    public let proxyPlaceholder: String
    public let clearProxy: String
    public let syncSection: String
    public let syncServerSub: String
    public let syncClientSub: String
    public let listenPort: String
    public let authCode: String
    public let startSyncServer: String
    public let stopSyncServer: String
    public let copyAddress: String
    public let serverAddress: String
    public let syncNow: String
    public let dislikeSection: String
    public let noDislikes: String
    public let cacheSection: String
    public let clearCache: String
    public let legacyMigrationHeader: String
    public let legacyMigrationTitle: String

    public static func forLanguage(_ lang: AppLanguage) -> AppStrings {
        switch lang.resolved {
        case .zhHans, .system: return zhHans
        case .zhHant: return zhHant
        case .en: return en
        }
    }

    public func sourceDisplayName(_ src: MusicSource) -> String {
        switch src {
        case .wy: return sourceWy
        case .tx: return sourceTx
        case .kw: return sourceKw
        case .kg: return sourceKg
        case .mg: return sourceMg
        case .local: return sourceLocal
        }
    }

    public func playModeName(_ mode: PlayMode) -> String {
        switch mode {
        case .listLoop: return playModeListLoop
        case .singleLoop: return playModeSingleLoop
        case .shuffle: return playModeShuffle
        case .order: return playModeOrder
        }
    }

    public func trackCountText(_ count: Int) -> String {
        "\(count) \(trackCountUnit)"
    }

    public static let zhHans = AppStrings(
        navSearch: "搜索",
        navLeaderboard: "排行榜",
        navSongList: "歌单广场",
        navMyPlaylists: "我的歌单",
        navDownloads: "下载管理",
        navSettings: "设置",
        play: "播放",
        pause: "暂停",
        playAll: "播放全部",
        refresh: "刷新",
        cancel: "取消",
        save: "保存",
        apply: "应用",
        delete: "删除",
        remove: "移除",
        retry: "重试",
        create: "创建",
        importBtn: "导入",
        clear: "清空",
        reset: "重置",
        close: "关闭",
        noLyrics: "暂无歌词",
        unknownArtist: "未知歌手",
        selectTrackHint: "选择歌曲开始播放",
        sourceAll: "聚合",
        sourceAuto: "自动识别",
        sourceWy: "网易云音乐",
        sourceTx: "QQ音乐",
        sourceKw: "酷我音乐",
        sourceKg: "酷狗音乐",
        sourceMg: "咪咕音乐",
        sourceLocal: "本地音乐",
        searchPlaceholder: "搜索歌曲、歌手、专辑...",
        searchAction: "搜索",
        hotSearch: "热门搜索",
        searchHistory: "搜索历史",
        noSearchResults: "未找到相关歌曲",
        allHot: "全部热门",
        collectPlaylist: "收藏歌单",
        newPlaylist: "新建歌单",
        playlistName: "歌单名称",
        importOnlinePlaylist: "在线导入歌单",
        importOnlineDesc: "直接粘贴网易云、QQ音乐、酷我、酷狗、咪咕的歌单链接、分享文案或纯歌单 ID，支持自动解析短链。",
        importOnlinePlaceholder: "例如：https://music.163.com/#/playlist?id=... 或直接粘贴分享文案",
        startImport: "开始导入",
        sourcePlatform: "来源平台",
        importLocalFolder: "导入本地音乐",
        recentPlays: "最近播放",
        deletePlaylist: "删除歌单",
        emptyPlaylist: "歌单里还没有歌曲",
        downloadsSubtitle: "自动写入封面与歌词标签，支持离线播放",
        inProgress: "进行中 / 未完成",
        downloaded: "已下载",
        noDownloads: "暂无下载任务",
        noDownloadsHint: "在任意歌曲右侧菜单中选择「下载音质」即可开始下载",
        revealInFinder: "在访达中显示",
        deleteDownloadRecord: "删除下载记录",
        playNow: "立即播放",
        addToPlaylist: "添加到歌单",
        downloadQuality: "下载音质",
        removeFromPlaylist: "从当前歌单移除",
        dislikeTrack: "不再推荐此歌曲",
        moreActions: "更多操作",
        favorite: "收藏",
        unfavorite: "取消收藏",
        playQueue: "播放队列",
        clearQueue: "清空队列",
        desktopLyric: "桌面歌词",
        lyricSync: "歌词同步",
        lyricOffsetTitle: "歌词时间偏移",
        lyricStyleTitle: "桌面歌词样式",
        sleepTimer: "定时关闭",
        sleepTimerOff: "未开启",
        sleepTimerAfterTrack: "播完当前歌曲后停止",
        sleepTimerFinishCurrent: "倒计时结束后播完当前歌曲再停止",
        sleepTimerCustomMinutes: "自定义分钟",
        sleepTimerMinutesUnit: "分钟",
        sleepTimerRemaining: "剩余时间",
        sleepTimerTriggeredToast: "定时关闭已生效，播放已暂停",
        sleepTimerSetToast: "已开启定时关闭",
        sleepTimerCancelledToast: "已取消定时关闭",
        sleepTimerAfterTrackToast: "将在当前歌曲播完后停止播放",
        coverTab: "封面",
        lyricsTab: "歌词",
        playModeListLoop: "列表循环",
        playModeSingleLoop: "单曲循环",
        playModeShuffle: "随机播放",
        playModeOrder: "顺序播放",
        previousTrack: "上一首",
        nextTrack: "下一首",
        openNowPlaying: "展开播放页",
        closeNowPlaying: "关闭播放页",
        volume: "音量",
        switchQuality: "切换音质",
        playbackSpeed: "播放倍速",
        toggleTranslation: "显示/隐藏翻译歌词",
        toggleRomaji: "显示/隐藏罗马音歌词",
        lyricDelay: "歌词延后 0.5 秒",
        lyricAdvance: "歌词提前 0.5 秒",
        lyricOffsetReset: "点击重置歌词时间偏移",
        decreaseFontSize: "减小字号",
        increaseFontSize: "增大字号",
        snapToTop: "贴顶固定到屏幕最上方",
        pinTop: "置顶到最前方",
        unpinTop: "已置顶（点击取消置顶）",
        lockDesktopLyric: "锁定歌词（鼠标穿透，可在菜单栏或设置中解锁）",
        lyricStyleSettings: "样式与时间偏移设置",
        clearSearch: "清空搜索",
        deleteUserApi: "删除此音源",
        dragToReorderPlaylist: "按住拖动可调整歌单顺序",
        showSecret: "显示",
        hideSecret: "隐藏",
        notPlaying: "未在播放",
        searchingAllSources: "正在全网搜索...",
        loadMore: "加载更多",
        leaderboardCategories: "榜单分类",
        loadingLeaderboard: "正在加载榜单...",
        loadingPlaylists: "正在加载歌单...",
        trackCountUnit: "首歌曲",
        sortLabel: "排序",
        sortHot: "最热",
        sortNew: "最新",
        playlistCreator: "创建者",
        noPlayHistory: "暂无播放记录",
        emptyPlaylistHint: "可以从搜索、榜单添加歌曲，或导入本地音乐文件夹",
        qualityLabel: "音质",
        lyricBadgeShort: "词",
        transBadgeShort: "译",
        romajiBadgeShort: "音",
        menuPlaybackControl: "播放控制",
        menuShowMainWindow: "显示主窗口",
        menuLockDesktopLyric: "锁定桌面歌词",
        menuUnlockDesktopLyric: "解锁桌面歌词",
        menuQuitApp: "退出 LX Music Me",
        legacyChooseDir: "选择目录",
        legacyOneClickImport: "一键导入",
        legacyDetectedDir: "已检测到原版数据目录",
        legacyNotDetectedDir: "未检测到默认原版目录，可手动选择 LxDatas 文件夹",
        legacyReadOnlyNote: "只读导入歌单、收藏、自定义音源、音质/代理/同步设置与搜索历史，不会修改原版数据。",
        legacyMobileNote: "可手动选择从电脑导出的 LxDatas 文件夹，只读导入歌单、收藏、自定义音源与设置。",
        userApiQuickJsDesc: "基于内置 QuickJS 引擎运行，支持市面上标准 .js 音源脚本",
        userApiEmptyHint: "尚未导入自定义音源。请点击右上角导入 .js 脚本以启用在线歌曲播放与下载。",
        userApiSupportedSources: "支持源",
        userApiUrlImportTitle: "在线导入自定义音源脚本",
        userApiUrlPlaceholder: "请输入 .js 脚本直链 URL (https://...)",
        appIconRealtimeDesc: "应用图标（实时切换 Dock 图标）",
        backupSectionTitle: "全量配置备份与恢复",
        backupSummaryDesc: "全量备份包含：全部歌单与收藏、自定义音源脚本、所有偏好设置、黑名单及搜索/播放历史",
        backupSaveConfig: "保存配置",
        backupSyncing: "正在同步备份数据...",
        backupRestoreBtn: "从备份恢复",
        backupNowBtn: "立即备份",
        backupLocalTab: "本地文件",
        backupS3Tab: "S3 存储",
        backupLocalSubtitle: "导出或导入本地 JSON 备份文件，适合离线归档与手动迁移",
        backupICloudSubtitle: "自动读写 iCloud 云盘/LXMusicMe/ 目录，Mac 与 iPhone 无缝同步",
        backupWebDAVSubtitle: "支持坚果云、Nextcloud、Alist、群晖等标准 WebDAV 服务",
        backupS3Subtitle: "兼容 AWS S3、Cloudflare R2、MinIO、阿里云 OSS、腾讯云 COS",
        backupGDriveSubtitle: "通过 Google Drive REST API v3 在个人云盘读写备份文件",
        backupOneDriveSubtitle: "通过 Microsoft Graph API 在 OneDrive /LXMusicMe/ 目录读写备份",
        backupLocalHint: "点击右下角「立即备份」选择保存位置，或点击「从备份恢复」选择已有的 .json 备份文件。",
        backupICloudConnected: "iCloud Drive 已连接（目录：iCloud 云盘/LXMusicMe/）",
        backupICloudMissing: "未检测到 iCloud Drive 目录，请在系统设置中开启 iCloud 云盘",
        backupFileNameLabel: "备份文件名",
        backupServerUrlLabel: "服务地址",
        backupUsernameLabel: "账号 / 邮箱",
        backupUsernamePlaceholder: "请输入 WebDAV 用户名",
        backupPasswordLabel: "应用密码",
        backupPasswordPlaceholder: "请输入 WebDAV 密码或应用专用密码",
        backupBucketPlaceholder: "存储桶名称",
        backupObjectKeyLabel: "对象路径",
        backupPathStyleLabel: "路径风格",
        backupPathStyleToggle: "启用 Path-Style（Cloudflare R2 / MinIO 推荐开启）",
        backupRegionPlaceholder: "auto 或 us-east-1",
        languageSection: "语言 / Language",
        languageLabel: "界面语言",
        appearanceSection: "外观与主题",
        themeColor: "主题配色",
        appIcon: "应用图标",
        playbackSection: "播放与音质",
        preferredQuality: "优先音质",
        autoSwitchSource: "自动跨平台换源（当某平台无版权或解析失败时）",
        showTranslation: "显示翻译歌词",
        showRomaji: "显示罗马音歌词",
        userApiHeader: "自定义音源",
        userApiSection: "自定义音源 (LX Music v2 脚本)",
        importLocalJs: "导入本地 .js 音源",
        importFromUrl: "在线链接导入",
        enabledBadge: "已启用",
        enableBtn: "启用",
        desktopLyricSection: "桌面歌词",
        alwaysOnTop: "始终置顶在所有窗口最上方",
        lockLyric: "锁定歌词位置（开启鼠标穿透，不遮挡点击）",
        fontSize: "字号大小",
        fontStyle: "字体样式",
        lyricColor: "歌词颜色",
        transColor: "翻译颜色",
        bgOpacity: "背景透明度",
        textOpacity: "文字不透明度",
        openDesktopLyric: "打开桌面歌词窗口",
        closeDesktopLyric: "关闭桌面歌词窗口",
        downloadSection: "下载设置",
        downloadDir: "下载目录",
        downloadDirPlaceholder: "留空默认 ~/Music/LXMusicMe",
        fileNameTemplate: "命名模板",
        writeMetadataTags: "自动写入音频元数据标签（封面/标题/歌手/专辑）",
        embedLyric: "内嵌同步歌词到音频文件",
        proxySection: "网络代理",
        currentMode: "当前模式",
        directMode: "直连模式",
        proxyEnabled: "已启用代理",
        proxyAddress: "代理地址",
        proxyPlaceholder: "留空直连，如 http://127.0.0.1:7890 或 socks5://127.0.0.1:7890",
        clearProxy: "清除(直连)",
        syncSection: "多端同步（局域网 WebSocket）",
        syncServerSub: "作为服务端（供手机或其他电脑直连同步歌单）",
        syncClientSub: "作为客户端（连接另一台已开启服务的设备）",
        listenPort: "监听端口",
        authCode: "连接码",
        startSyncServer: "开启同步服务",
        stopSyncServer: "停止服务",
        copyAddress: "复制地址",
        serverAddress: "服务器地址",
        syncNow: "立即同步",
        dislikeSection: "不喜欢黑名单",
        noDislikes: "暂无黑名单规则",
        cacheSection: "数据与缓存",
        clearCache: "清理歌词与链接缓存",
        legacyMigrationHeader: "原版配置迁移",
        legacyMigrationTitle: "从原版 LX Music 一键迁移"
    )

    public static let zhHant = AppStrings(
        navSearch: "搜尋",
        navLeaderboard: "排行榜",
        navSongList: "歌單廣場",
        navMyPlaylists: "我的歌單",
        navDownloads: "下載管理",
        navSettings: "設定",
        play: "播放",
        pause: "暫停",
        playAll: "播放全部",
        refresh: "重新整理",
        cancel: "取消",
        save: "儲存",
        apply: "套用",
        delete: "刪除",
        remove: "移除",
        retry: "重試",
        create: "建立",
        importBtn: "匯入",
        clear: "清空",
        reset: "重設",
        close: "關閉",
        noLyrics: "暫無歌詞",
        unknownArtist: "未知歌手",
        selectTrackHint: "選擇歌曲開始播放",
        sourceAll: "聚合",
        sourceAuto: "自動辨識",
        sourceWy: "網易雲音樂",
        sourceTx: "QQ音樂",
        sourceKw: "酷我音樂",
        sourceKg: "酷狗音樂",
        sourceMg: "咪咕音樂",
        sourceLocal: "本機音樂",
        searchPlaceholder: "搜尋歌曲、歌手、專輯...",
        searchAction: "搜尋",
        hotSearch: "熱門搜尋",
        searchHistory: "搜尋紀錄",
        noSearchResults: "找不到相關歌曲",
        allHot: "全部熱門",
        collectPlaylist: "收藏歌單",
        newPlaylist: "新增歌單",
        playlistName: "歌單名稱",
        importOnlinePlaylist: "線上匯入歌單",
        importOnlineDesc: "直接貼上網易雲、QQ音樂、酷我、酷狗、咪咕的歌單連結、分享文案或純歌單 ID，支援自動解析短鏈。",
        importOnlinePlaceholder: "例如：https://music.163.com/#/playlist?id=... 或直接貼上分享文案",
        startImport: "開始匯入",
        sourcePlatform: "來源平台",
        importLocalFolder: "匯入本機音樂",
        recentPlays: "最近播放",
        deletePlaylist: "刪除歌單",
        emptyPlaylist: "歌單裡還沒有歌曲",
        downloadsSubtitle: "自動寫入封面與歌詞標籤，支援離線播放",
        inProgress: "進行中 / 未完成",
        downloaded: "已下載",
        noDownloads: "暫無下載任務",
        noDownloadsHint: "在任意歌曲右側選單中選擇「下載音質」即可開始下載",
        revealInFinder: "在 Finder 中顯示",
        deleteDownloadRecord: "刪除下載紀錄",
        playNow: "立即播放",
        addToPlaylist: "加入到歌單",
        downloadQuality: "下載音質",
        removeFromPlaylist: "從目前歌單移除",
        dislikeTrack: "不再推薦此歌曲",
        moreActions: "更多操作",
        favorite: "收藏",
        unfavorite: "取消收藏",
        playQueue: "播放佇列",
        clearQueue: "清空佇列",
        desktopLyric: "桌面歌詞",
        lyricSync: "歌詞同步",
        lyricOffsetTitle: "歌詞時間偏移",
        lyricStyleTitle: "桌面歌詞樣式",
        sleepTimer: "定時關閉",
        sleepTimerOff: "未開啟",
        sleepTimerAfterTrack: "播完目前歌曲後停止",
        sleepTimerFinishCurrent: "倒數結束後播完目前歌曲再停止",
        sleepTimerCustomMinutes: "自訂分鐘",
        sleepTimerMinutesUnit: "分鐘",
        sleepTimerRemaining: "剩餘時間",
        sleepTimerTriggeredToast: "定時關閉已生效，播放已暫停",
        sleepTimerSetToast: "已開啟定時關閉",
        sleepTimerCancelledToast: "已取消定時關閉",
        sleepTimerAfterTrackToast: "將在目前歌曲播完後停止播放",
        coverTab: "封面",
        lyricsTab: "歌詞",
        playModeListLoop: "列表循環",
        playModeSingleLoop: "單曲循環",
        playModeShuffle: "隨機播放",
        playModeOrder: "順序播放",
        previousTrack: "上一首",
        nextTrack: "下一首",
        openNowPlaying: "展開播放頁",
        closeNowPlaying: "關閉播放頁",
        volume: "音量",
        switchQuality: "切換音質",
        playbackSpeed: "播放倍速",
        toggleTranslation: "顯示/隱藏翻譯歌詞",
        toggleRomaji: "顯示/隱藏羅馬音歌詞",
        lyricDelay: "歌詞延後 0.5 秒",
        lyricAdvance: "歌詞提前 0.5 秒",
        lyricOffsetReset: "點擊重設歌詞時間偏移",
        decreaseFontSize: "減小字體",
        increaseFontSize: "增大字體",
        snapToTop: "貼頂固定到螢幕最上方",
        pinTop: "置頂到最前方",
        unpinTop: "已置頂（點擊取消置頂）",
        lockDesktopLyric: "鎖定歌詞（滑鼠穿透，可在選單列或設定中解鎖）",
        lyricStyleSettings: "樣式與時間偏移設定",
        clearSearch: "清空搜尋",
        deleteUserApi: "刪除此音源",
        dragToReorderPlaylist: "按住拖曳可調整歌單順序",
        showSecret: "顯示",
        hideSecret: "隱藏",
        notPlaying: "未在播放",
        searchingAllSources: "正在全網搜尋...",
        loadMore: "載入更多",
        leaderboardCategories: "榜單分類",
        loadingLeaderboard: "正在載入榜單...",
        loadingPlaylists: "正在載入歌單...",
        trackCountUnit: "首歌曲",
        sortLabel: "排序",
        sortHot: "最熱",
        sortNew: "最新",
        playlistCreator: "建立者",
        noPlayHistory: "暫無播放紀錄",
        emptyPlaylistHint: "可以從搜尋、榜單加入歌曲，或匯入本機音樂資料夾",
        qualityLabel: "音質",
        lyricBadgeShort: "詞",
        transBadgeShort: "譯",
        romajiBadgeShort: "音",
        menuPlaybackControl: "播放控制",
        menuShowMainWindow: "顯示主視窗",
        menuLockDesktopLyric: "鎖定桌面歌詞",
        menuUnlockDesktopLyric: "解鎖桌面歌詞",
        menuQuitApp: "結束 LX Music Me",
        legacyChooseDir: "選擇目錄",
        legacyOneClickImport: "一鍵匯入",
        legacyDetectedDir: "已偵測到原版資料目錄",
        legacyNotDetectedDir: "未偵測到預設原版目錄，可手動選擇 LxDatas 資料夾",
        legacyReadOnlyNote: "唯讀匯入歌單、收藏、自訂音源、音質/代理/同步設定與搜尋紀錄，不會修改原版資料。",
        legacyMobileNote: "可手動選擇從電腦匯出的 LxDatas 資料夾，唯讀匯入歌單、收藏、自訂音源與設定。",
        userApiQuickJsDesc: "基於內建 QuickJS 引擎執行，支援市面上標準 .js 音源腳本",
        userApiEmptyHint: "尚未匯入自訂音源。請點擊右上角匯入 .js 腳本以啟用線上歌曲播放與下載。",
        userApiSupportedSources: "支援來源",
        userApiUrlImportTitle: "線上匯入自訂音源腳本",
        userApiUrlPlaceholder: "請輸入 .js 腳本直鏈 URL (https://...)",
        appIconRealtimeDesc: "應用程式圖示（即時切換 Dock 圖示）",
        backupSectionTitle: "全量設定備份與還原",
        backupSummaryDesc: "全量備份包含：全部歌單與收藏、自訂音源腳本、所有偏好設定、黑名單及搜尋/播放紀錄",
        backupSaveConfig: "儲存設定",
        backupSyncing: "正在同步備份資料...",
        backupRestoreBtn: "從備份還原",
        backupNowBtn: "立即備份",
        backupLocalTab: "本機檔案",
        backupS3Tab: "S3 儲存",
        backupLocalSubtitle: "匯出或匯入本機 JSON 備份檔案，適合離線封存與手動遷移",
        backupICloudSubtitle: "自動讀寫 iCloud 雲碟/LXMusicMe/ 目錄，Mac 與 iPhone 無縫同步",
        backupWebDAVSubtitle: "支援堅果雲、Nextcloud、Alist、群暉等標準 WebDAV 服務",
        backupS3Subtitle: "相容 AWS S3、Cloudflare R2、MinIO、阿里雲 OSS、騰訊雲 COS",
        backupGDriveSubtitle: "透過 Google Drive REST API v3 在個人雲端硬碟讀寫備份檔案",
        backupOneDriveSubtitle: "透過 Microsoft Graph API 在 OneDrive /LXMusicMe/ 目錄讀寫備份",
        backupLocalHint: "點擊右下角「立即備份」選擇儲存位置，或點擊「從備份還原」選擇已有的 .json 備份檔案。",
        backupICloudConnected: "iCloud Drive 已連線（目錄：iCloud 雲碟/LXMusicMe/）",
        backupICloudMissing: "未偵測到 iCloud Drive 目錄，請在系統設定中開啟 iCloud 雲碟",
        backupFileNameLabel: "備份檔名",
        backupServerUrlLabel: "服務位址",
        backupUsernameLabel: "帳號 / 信箱",
        backupUsernamePlaceholder: "請輸入 WebDAV 使用者名稱",
        backupPasswordLabel: "應用程式密碼",
        backupPasswordPlaceholder: "請輸入 WebDAV 密碼或應用程式專用密碼",
        backupBucketPlaceholder: "儲存桶名稱",
        backupObjectKeyLabel: "物件路徑",
        backupPathStyleLabel: "路徑風格",
        backupPathStyleToggle: "啟用 Path-Style（Cloudflare R2 / MinIO 建議開啟）",
        backupRegionPlaceholder: "auto 或 us-east-1",
        languageSection: "語言 / Language",
        languageLabel: "介面語言",
        appearanceSection: "外觀與主題",
        themeColor: "主題配色",
        appIcon: "應用程式圖示",
        playbackSection: "播放與音質",
        preferredQuality: "優先音質",
        autoSwitchSource: "自動跨平台換源（當某平台無版權或解析失敗時）",
        showTranslation: "顯示翻譯歌詞",
        showRomaji: "顯示羅馬音歌詞",
        userApiHeader: "自訂音源",
        userApiSection: "自訂音源 (LX Music v2 腳本)",
        importLocalJs: "匯入本機 .js 音源",
        importFromUrl: "線上連結匯入",
        enabledBadge: "已啟用",
        enableBtn: "啟用",
        desktopLyricSection: "桌面歌詞",
        alwaysOnTop: "始終置頂於所有視窗最上方",
        lockLyric: "鎖定歌詞位置（開啟滑鼠穿透，不遮擋點擊）",
        fontSize: "字體大小",
        fontStyle: "字型樣式",
        lyricColor: "歌詞顏色",
        transColor: "翻譯顏色",
        bgOpacity: "背景透明度",
        textOpacity: "文字不透明度",
        openDesktopLyric: "開啟桌面歌詞視窗",
        closeDesktopLyric: "關閉桌面歌詞視窗",
        downloadSection: "下載設定",
        downloadDir: "下載目錄",
        downloadDirPlaceholder: "留空預設 ~/Music/LXMusicMe",
        fileNameTemplate: "命名範本",
        writeMetadataTags: "自動寫入音訊中繼資料標籤（封面/標題/歌手/專輯）",
        embedLyric: "內嵌同步歌詞至音訊檔案",
        proxySection: "網路代理",
        currentMode: "目前模式",
        directMode: "直連模式",
        proxyEnabled: "已啟用代理",
        proxyAddress: "代理位址",
        proxyPlaceholder: "留空直連，如 http://127.0.0.1:7890 或 socks5://127.0.0.1:7890",
        clearProxy: "清除(直連)",
        syncSection: "多端同步（區網 WebSocket）",
        syncServerSub: "作為伺服端（供手機或其他電腦直連同步歌單）",
        syncClientSub: "作為用戶端（連線另一台已開啟服務的裝置）",
        listenPort: "監聽埠號",
        authCode: "連線碼",
        startSyncServer: "開啟同步服務",
        stopSyncServer: "停止服務",
        copyAddress: "複製位址",
        serverAddress: "伺服器位址",
        syncNow: "立即同步",
        dislikeSection: "不喜歡黑名單",
        noDislikes: "暫無黑名單規則",
        cacheSection: "資料與快取",
        clearCache: "清理歌詞與連結快取",
        legacyMigrationHeader: "原版設定遷移",
        legacyMigrationTitle: "從原版 LX Music 一鍵遷移"
    )

    public static let en = AppStrings(
        navSearch: "Search",
        navLeaderboard: "Charts",
        navSongList: "Playlists",
        navMyPlaylists: "Library",
        navDownloads: "Downloads",
        navSettings: "Settings",
        play: "Play",
        pause: "Pause",
        playAll: "Play All",
        refresh: "Refresh",
        cancel: "Cancel",
        save: "Save",
        apply: "Apply",
        delete: "Delete",
        remove: "Remove",
        retry: "Retry",
        create: "Create",
        importBtn: "Import",
        clear: "Clear",
        reset: "Reset",
        close: "Close",
        noLyrics: "No Lyrics",
        unknownArtist: "Unknown Artist",
        selectTrackHint: "Select a track to play",
        sourceAll: "All",
        sourceAuto: "Auto Detect",
        sourceWy: "NetEase",
        sourceTx: "QQ Music",
        sourceKw: "Kuwo",
        sourceKg: "Kugou",
        sourceMg: "Migu",
        sourceLocal: "Local",
        searchPlaceholder: "Search songs, artists, albums...",
        searchAction: "Search",
        hotSearch: "Trending",
        searchHistory: "Recent Searches",
        noSearchResults: "No matching tracks found",
        allHot: "All Popular",
        collectPlaylist: "Save Playlist",
        newPlaylist: "New Playlist",
        playlistName: "Playlist Name",
        importOnlinePlaylist: "Import Online Playlist",
        importOnlineDesc: "Paste a playlist link, share text (short links supported), or raw ID from NetEase, QQ Music, Kuwo, Kugou, or Migu.",
        importOnlinePlaceholder: "e.g. https://music.163.com/#/playlist?id=... or share text",
        startImport: "Import",
        sourcePlatform: "Platform",
        importLocalFolder: "Import Local Music",
        recentPlays: "Recently Played",
        deletePlaylist: "Delete Playlist",
        emptyPlaylist: "No tracks in this playlist yet",
        downloadsSubtitle: "Auto-tagged with cover art & lyrics, ready for offline playback",
        inProgress: "In Progress / Failed",
        downloaded: "Downloaded",
        noDownloads: "No Downloads",
        noDownloadsHint: "Choose 'Download Quality' from any track's menu to start downloading",
        revealInFinder: "Reveal in Finder",
        deleteDownloadRecord: "Remove Download",
        playNow: "Play Now",
        addToPlaylist: "Add to Playlist",
        downloadQuality: "Download Quality",
        removeFromPlaylist: "Remove from Playlist",
        dislikeTrack: "Dislike Track",
        moreActions: "More Actions",
        favorite: "Favorite",
        unfavorite: "Unfavorite",
        playQueue: "Play Queue",
        clearQueue: "Clear Queue",
        desktopLyric: "Desktop Lyrics",
        lyricSync: "Lyric Sync",
        lyricOffsetTitle: "Lyric Time Offset",
        lyricStyleTitle: "Desktop Lyric Style",
        sleepTimer: "Sleep Timer",
        sleepTimerOff: "Off",
        sleepTimerAfterTrack: "Stop after current track",
        sleepTimerFinishCurrent: "Finish current track before stopping",
        sleepTimerCustomMinutes: "Custom minutes",
        sleepTimerMinutesUnit: "min",
        sleepTimerRemaining: "Remaining",
        sleepTimerTriggeredToast: "Sleep timer finished — playback paused",
        sleepTimerSetToast: "Sleep timer started",
        sleepTimerCancelledToast: "Sleep timer cancelled",
        sleepTimerAfterTrackToast: "Playback will stop after current track",
        coverTab: "Cover",
        lyricsTab: "Lyrics",
        playModeListLoop: "Repeat All",
        playModeSingleLoop: "Repeat One",
        playModeShuffle: "Shuffle",
        playModeOrder: "Play in Order",
        previousTrack: "Previous Track",
        nextTrack: "Next Track",
        openNowPlaying: "Open Now Playing",
        closeNowPlaying: "Close Now Playing",
        volume: "Volume",
        switchQuality: "Switch Quality",
        playbackSpeed: "Playback Speed",
        toggleTranslation: "Toggle Translation",
        toggleRomaji: "Toggle Romaji",
        lyricDelay: "Delay Lyrics 0.5s",
        lyricAdvance: "Advance Lyrics 0.5s",
        lyricOffsetReset: "Reset Lyric Offset",
        decreaseFontSize: "Decrease Font Size",
        increaseFontSize: "Increase Font Size",
        snapToTop: "Snap to Top",
        pinTop: "Pin on Top",
        unpinTop: "Pinned (Click to Unpin)",
        lockDesktopLyric: "Lock Lyrics (Click-Through; Unlock in Menu Bar or Settings)",
        lyricStyleSettings: "Style & Sync Offset",
        clearSearch: "Clear Search",
        deleteUserApi: "Delete Source",
        dragToReorderPlaylist: "Drag to Reorder Playlist",
        showSecret: "Show",
        hideSecret: "Hide",
        notPlaying: "Not Playing",
        searchingAllSources: "Searching...",
        loadMore: "Load More",
        leaderboardCategories: "Charts",
        loadingLeaderboard: "Loading chart...",
        loadingPlaylists: "Loading playlists...",
        trackCountUnit: "tracks",
        sortLabel: "Sort",
        sortHot: "Popular",
        sortNew: "Newest",
        playlistCreator: "By",
        noPlayHistory: "No Play History",
        emptyPlaylistHint: "Add tracks from Search or Charts, or import a local music folder",
        qualityLabel: "Quality",
        lyricBadgeShort: "Lrc",
        transBadgeShort: "Tr",
        romajiBadgeShort: "Ro",
        menuPlaybackControl: "Playback",
        menuShowMainWindow: "Show Main Window",
        menuLockDesktopLyric: "Lock Desktop Lyrics",
        menuUnlockDesktopLyric: "Unlock Desktop Lyrics",
        menuQuitApp: "Quit LX Music Me",
        legacyChooseDir: "Choose Folder",
        legacyOneClickImport: "Import Now",
        legacyDetectedDir: "Detected legacy data folder",
        legacyNotDetectedDir: "Legacy folder not detected; choose LxDatas manually",
        legacyReadOnlyNote: "Read-only import of playlists, favorites, custom sources, playback/proxy/sync settings, and search history. Original data is untouched.",
        legacyMobileNote: "Select an exported LxDatas folder to import playlists, favorites, custom sources, and settings (read-only).",
        userApiQuickJsDesc: "Powered by built-in QuickJS engine; supports standard LX Music v2 .js scripts",
        userApiEmptyHint: "No custom music source yet. Import a .js script above to enable online playback & downloads.",
        userApiSupportedSources: "Sources",
        userApiUrlImportTitle: "Import Custom Source from URL",
        userApiUrlPlaceholder: "Direct .js script URL (https://...)",
        appIconRealtimeDesc: "App Icon (updates Dock icon immediately)",
        backupSectionTitle: "Full Backup & Restore",
        backupSummaryDesc: "Includes all playlists, favorites, custom source scripts, preferences, dislikes, and search/play history",
        backupSaveConfig: "Save Config",
        backupSyncing: "Syncing backup...",
        backupRestoreBtn: "Restore",
        backupNowBtn: "Back Up Now",
        backupLocalTab: "Local File",
        backupS3Tab: "S3 Storage",
        backupLocalSubtitle: "Export or import a local JSON backup for offline archival or manual migration",
        backupICloudSubtitle: "Auto-sync via iCloud Drive/LXMusicMe/ across Mac and iPhone",
        backupWebDAVSubtitle: "Supports Jianguoyun, Nextcloud, Alist, Synology, and standard WebDAV",
        backupS3Subtitle: "Compatible with AWS S3, Cloudflare R2, MinIO, Aliyun OSS, Tencent COS",
        backupGDriveSubtitle: "Read & write backup files in Google Drive via REST API v3",
        backupOneDriveSubtitle: "Read & write backups in OneDrive /LXMusicMe/ via Microsoft Graph API",
        backupLocalHint: "Click 'Back Up Now' to save a JSON file, or 'Restore' to import an existing backup.",
        backupICloudConnected: "iCloud Drive connected (Folder: iCloud Drive/LXMusicMe/)",
        backupICloudMissing: "iCloud Drive not found. Please enable iCloud Drive in System Settings",
        backupFileNameLabel: "File Name",
        backupServerUrlLabel: "Server URL",
        backupUsernameLabel: "Username",
        backupUsernamePlaceholder: "WebDAV username or email",
        backupPasswordLabel: "Password",
        backupPasswordPlaceholder: "WebDAV password or app-specific password",
        backupBucketPlaceholder: "Bucket name",
        backupObjectKeyLabel: "Object Key",
        backupPathStyleLabel: "Path Style",
        backupPathStyleToggle: "Enable Path-Style (recommended for Cloudflare R2 / MinIO)",
        backupRegionPlaceholder: "auto or us-east-1",
        languageSection: "Language",
        languageLabel: "App Language",
        appearanceSection: "Appearance & Theme",
        themeColor: "Accent Theme",
        appIcon: "App Icon",
        playbackSection: "Playback & Quality",
        preferredQuality: "Preferred Quality",
        autoSwitchSource: "Auto cross-source fallback when unavailable",
        showTranslation: "Show translated lyrics",
        showRomaji: "Show romaji lyrics",
        userApiHeader: "Custom Sources",
        userApiSection: "Custom Music Sources (LX Music v2)",
        importLocalJs: "Import Local .js",
        importFromUrl: "Import from URL",
        enabledBadge: "Active",
        enableBtn: "Enable",
        desktopLyricSection: "Desktop Lyrics",
        alwaysOnTop: "Always float above all windows",
        lockLyric: "Lock position (click-through mode)",
        fontSize: "Font Size",
        fontStyle: "Font Style",
        lyricColor: "Lyric Color",
        transColor: "Translation Color",
        bgOpacity: "Background Opacity",
        textOpacity: "Text Opacity",
        openDesktopLyric: "Show Desktop Lyrics",
        closeDesktopLyric: "Hide Desktop Lyrics",
        downloadSection: "Downloads",
        downloadDir: "Folder",
        downloadDirPlaceholder: "Default: ~/Music/LXMusicMe",
        fileNameTemplate: "Filename",
        writeMetadataTags: "Write metadata tags (cover / title / artist / album)",
        embedLyric: "Embed synced lyrics into audio files",
        proxySection: "Network Proxy",
        currentMode: "Status",
        directMode: "Direct",
        proxyEnabled: "Proxy Active",
        proxyAddress: "Proxy URL",
        proxyPlaceholder: "Leave empty for direct, or http:// / socks5://127.0.0.1:7890",
        clearProxy: "Clear (Direct)",
        syncSection: "Multi-Device Sync (LAN WebSocket)",
        syncServerSub: "Server Mode (allow phones / desktops on LAN to sync)",
        syncClientSub: "Client Mode (connect to another running device)",
        listenPort: "Port",
        authCode: "Auth Code",
        startSyncServer: "Start Server",
        stopSyncServer: "Stop Server",
        copyAddress: "Copy URL",
        serverAddress: "Server URL",
        syncNow: "Sync Now",
        dislikeSection: "Disliked Tracks",
        noDislikes: "No disliked rules",
        cacheSection: "Data & Cache",
        clearCache: "Clear Lyric & URL Cache",
        legacyMigrationHeader: "Legacy Migration",
        legacyMigrationTitle: "Migrate from Original LX Music"
    )
}
