import Foundation
import LxCoreFFI
import Observation
import SwiftUI

public enum SidebarTab: String, CaseIterable, Identifiable {
    case search = "搜索"
    case leaderboard = "排行榜"
    case songList = "歌单广场"
    case myPlaylists = "我的歌单"
    case downloads = "下载管理"
    case settings = "设置"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .search: return "magnifyingglass"
        case .leaderboard: return "chart.bar"
        case .songList: return "square.grid.2x2"
        case .myPlaylists: return "music.note.list"
        case .downloads: return "arrow.down.circle"
        case .settings: return "gearshape"
        }
    }
}

@MainActor
@Observable
public final class AppState {
    public let engine: LxEngineHandle
    public let player: AudioPlayer

    public var selectedTab: SidebarTab = .search
    public var showNowPlaying: Bool = false
    public var showQueueSheet: Bool = false
    public var showSleepTimerSheet: Bool = false
    public var isDesktopLyricOpen: Bool = false

    // Settings & Theme & Language
    public var settings: AppSettings
    public var theme: AppTheme { AppTheme.resolve(settings.theme_id) }
    public var language: AppLanguage {
        AppLanguage(rawValue: settings.extra["app.language"] ?? "") ?? .system
    }
    public var strings: AppStrings {
        AppStrings.forLanguage(language)
    }

    public func setLanguage(_ lang: AppLanguage) {
        settings.extra["app.language"] = lang.rawValue
        saveSettings()
    }

    // Playlists & Library
    public var playlists: [Playlist] = []
    public var selectedPlaylistId: String = "default"
    public var currentPlaylistTracks: [MusicTrack] = []
    public var lovedTrackIds: Set<String> = []
    public var playHistory: [MusicTrack] = []

    // Search
    public var searchKeyword: String = ""
    public var searchSource: String = "all"
    public var searchTracks: [MusicTrack] = []
    public var searchTotal: UInt32 = 0
    public var searchPage: UInt32 = 1
    public var isSearching: Bool = false
    public var hotKeywords: [String] = []
    public var searchHistory: [String] = []
    public var searchTips: [String] = []

    // Leaderboard
    public var leaderboardSource: MusicSource = .wy
    public var leaderboardBoards: [LeaderboardBoard] = []
    public var selectedBoard: LeaderboardBoard?
    public var leaderboardTracks: [MusicTrack] = []
    public var isLoadingLeaderboard: Bool = false

    // Song List Square
    public var songListSource: MusicSource = .wy
    public var songListTags: [SongListTag] = []
    public var selectedTagId: String = ""
    public var songListSort: String = "hot"
    public var songLists: [SongListSummary] = []
    public var isLoadingSongLists: Bool = false
    public var activeSongListDetail: SongListDetail?

    // User APIs
    public var userApis: [UserApiInfo] = []

    // Downloads & Dislikes
    public var downloads: [DownloadTask] = []
    public var dislikeRules: [DislikeRule] = []

    // Legacy Migration & Cloud Backup
    public var detectedLegacyDir: String?
    public var isImportingLegacy: Bool = false
    public var isICloudAvailable: Bool = false
    public var isBackupBusy: Bool = false

    // Toast Notification
    public var toastMessage: String?

    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    public init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dataDir = appSupport.appendingPathComponent("LXMusicMe", isDirectory: true).path
        self.engine = try! LxEngineHandle(dataDir: dataDir)
        self.player = AudioPlayer()

        let defaultSettings = AppSettings(
            preferred_quality: .flac,
            auto_switch_source: true,
            download_dir: "",
            file_name_template: "{singer} - {name}",
            write_metadata_tags: true,
            embed_lyric_in_file: true,
            max_concurrent_downloads: 3,
            proxy_url: nil,
            active_user_api_id: nil,
            sync_server_url: nil,
            sync_auth_code: nil,
            theme_id: "emerald",
            desktop_lyric_enabled: false,
            desktop_lyric_locked: false,
            desktop_lyric_font_size: 24.0,
            show_translation: true,
            show_romaji: false,
            extra: [:]
        )

        if let json = try? engine.getSettings(),
           let loaded = try? JSONDecoder().decode(AppSettings.self, from: Data(json.utf8)) {
            self.settings = loaded
        } else {
            self.settings = defaultSettings
        }

        wirePlayerCallbacks()
        Task { await bootstrap() }
    }

    private func wirePlayerCallbacks() {
        player.onRequestResolveUrl = { [weak self] track, quality in
            guard let self else { throw NSError(domain: "AppState", code: -1) }
            let trackJson = try String(data: self.encoder.encode(track), encoding: .utf8)!
            let resJson = try await self.engine.resolveAudioUrl(
                trackJson: trackJson,
                preferredQuality: quality?.rawValue
            )
            return try self.decoder.decode(ResolvedAudioUrl.self, from: Data(resJson.utf8))
        }

        player.onRequestLyric = { [weak self] track in
            guard let self else { return nil }
            guard let trackJson = try? String(data: self.encoder.encode(track), encoding: .utf8),
                  let resJson = try? await self.engine.getLyric(trackJson: trackJson),
                  let bundle = try? self.decoder.decode(LyricBundle.self, from: Data(resJson.utf8))
            else { return nil }
            return bundle
        }

        player.onTrackStarted = { [weak self] track in
            guard let self else { return }
            if let json = try? String(data: self.encoder.encode(track), encoding: .utf8) {
                try? self.engine.recordPlay(trackJson: json)
            }
            self.reloadPlayHistory()
        }

        player.onSleepTimerTriggered = { [weak self] in
            guard let self else { return }
            self.showToast(self.strings.sleepTimerTriggeredToast)
        }
    }

    public func bootstrap() async {
        #if os(macOS)
        AppIconOption.applyDockIcon(id: settings.extra["app.icon"] ?? "emerald")
        #endif
        detectedLegacyDir = engine.detectLegacyLxDir()
        isICloudAvailable = engine.isIcloudAvailable()
        _ = try? await engine.initActiveUserApi()
        reloadPlaylists()
        reloadUserApis()
        reloadDownloads()
        reloadDislikes()
        reloadPlayHistory()
        reloadSearchHistory()
        Task { await player.preloadLyricIfNeeded() }
        await loadHotSearch()
        loadLeaderboardBoards(for: leaderboardSource)
        if let first = leaderboardBoards.first {
            await selectLeaderboard(first)
        }
        loadSongListTags(for: songListSource)
        await loadSongListPage()
    }

    public func showToast(_ msg: String) {
        toastMessage = msg
        Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if toastMessage == msg {
                toastMessage = nil
            }
        }
    }

    // ==================== Search ====================

    public func performSearch(page: UInt32 = 1) async {
        let kw = searchKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !kw.isEmpty else { return }
        isSearching = true
        searchTips = []
        defer { isSearching = false }
        do {
            let json = try await engine.search(source: searchSource, keyword: kw, page: page, limit: 30)
            let res = try decoder.decode(SearchResult.self, from: Data(json.utf8))
            if page == 1 {
                searchTracks = res.tracks
            } else {
                searchTracks.append(contentsOf: res.tracks)
            }
            searchTotal = res.total
            searchPage = page
            reloadSearchHistory()
        } catch {
            showToast("搜索失败: \(error.localizedDescription)")
        }
    }

    public func loadHotSearch() async {
        let src = searchSource == "all" ? "wy" : searchSource
        if let words = try? await engine.hotSearch(source: src) {
            hotKeywords = Array(words.prefix(15))
        }
    }

    public func fetchSearchTips(for keyword: String) async {
        let kw = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard kw.count >= 1 else {
            searchTips = []
            return
        }
        let src = searchSource == "all" ? "kw" : searchSource
        if let tips = try? await engine.searchTips(source: src, keyword: kw) {
            searchTips = Array(tips.prefix(8))
        }
    }

    public func reloadSearchHistory() {
        searchHistory = (try? engine.searchHistory(limit: 15)) ?? []
    }

    public func clearSearchHistory() {
        try? engine.clearSearchHistory()
        searchHistory = []
    }

    // ==================== Leaderboard ====================

    public func loadLeaderboardBoards(for source: MusicSource) {
        leaderboardSource = source
        if let json = try? engine.leaderboardBoards(source: source.rawValue),
           let boards = try? decoder.decode([LeaderboardBoard].self, from: Data(json.utf8)) {
            leaderboardBoards = boards
        }
    }

    public func selectLeaderboard(_ board: LeaderboardBoard) async {
        selectedBoard = board
        isLoadingLeaderboard = true
        defer { isLoadingLeaderboard = false }
        do {
            let json = try await engine.leaderboardDetail(
                source: board.source.rawValue,
                bangId: board.bang_id,
                page: 1,
                limit: 100
            )
            let detail = try decoder.decode(LeaderboardDetail.self, from: Data(json.utf8))
            leaderboardTracks = detail.tracks
        } catch {
            showToast("加载榜单失败: \(error.localizedDescription)")
        }
    }

    // ==================== Song List Square ====================

    public func loadSongListTags(for source: MusicSource) {
        songListSource = source
        if let json = try? engine.songListTags(source: source.rawValue),
           let tags = try? decoder.decode([SongListTag].self, from: Data(json.utf8)) {
            songListTags = tags
            selectedTagId = tags.first?.id ?? ""
        }
    }

    public func loadSongListPage(page: UInt32 = 1) async {
        isLoadingSongLists = true
        defer { isLoadingSongLists = false }
        do {
            let json = try await engine.songListPage(
                source: songListSource.rawValue,
                tagId: selectedTagId,
                sort: songListSort,
                page: page,
                limit: 30
            )
            let res = try decoder.decode(SongListPage.self, from: Data(json.utf8))
            songLists = res.lists
        } catch {
            showToast("加载歌单广场失败: \(error.localizedDescription)")
        }
    }

    public func openSongListDetail(_ summary: SongListSummary) async {
        do {
            let json = try await engine.songListDetail(
                source: summary.source.rawValue,
                listId: summary.id,
                page: 1,
                limit: 200
            )
            activeSongListDetail = try decoder.decode(SongListDetail.self, from: Data(json.utf8))
        } catch {
            showToast("加载歌单详情失败: \(error.localizedDescription)")
        }
    }

    // ==================== Playlists & Library ====================

    public func reloadPlaylists() {
        if let json = try? engine.listPlaylists(),
           let list = try? decoder.decode([Playlist].self, from: Data(json.utf8)) {
            playlists = list
        }
        loadPlaylistTracks(selectedPlaylistId)
        if let loveJson = try? engine.getPlaylistTracks(playlistId: "love"),
           let loveTracks = try? decoder.decode([MusicTrack].self, from: Data(loveJson.utf8)) {
            lovedTrackIds = Set(loveTracks.map(\.id))
        }
    }

    public func loadPlaylistTracks(_ playlistId: String) {
        selectedPlaylistId = playlistId
        if let json = try? engine.getPlaylistTracks(playlistId: playlistId),
           let tracks = try? decoder.decode([MusicTrack].self, from: Data(json.utf8)) {
            currentPlaylistTracks = tracks
        }
    }

    public func createPlaylist(name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        _ = try? engine.createPlaylist(name: trimmed)
        reloadPlaylists()
        showToast("已创建歌单「\(trimmed)」")
    }

    public func importOnlinePlaylist(sourceHint: String?, linkOrId: String) async -> Bool {
        let trimmed = linkOrId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            showToast("请输入歌单链接或 ID")
            return false
        }
        let hint = (sourceHint == nil || sourceHint == "auto") ? nil : sourceHint
        do {
            let json = try await engine.importOnlinePlaylist(sourceHint: hint, linkOrId: trimmed)
            let pl = try decoder.decode(Playlist.self, from: Data(json.utf8))
            reloadPlaylists()
            loadPlaylistTracks(pl.id)
            showToast("已导入歌单「\(pl.name)」(\(pl.track_count) 首)")
            return true
        } catch {
            showToast("导入歌单失败: \(error.localizedDescription)")
            return false
        }
    }

    public func deletePlaylist(id: String) {
        try? engine.deletePlaylist(id: id)
        if selectedPlaylistId == id {
            selectedPlaylistId = "default"
        }
        reloadPlaylists()
    }

    public func addTrack(_ track: MusicTrack, toPlaylist playlistId: String) {
        guard let json = try? String(data: encoder.encode([track]), encoding: .utf8) else { return }
        try? engine.addTracksToPlaylist(playlistId: playlistId, tracksJson: json, prepend: false)
        reloadPlaylists()
        showToast("已添加到歌单")
    }

    public func removeTrack(_ trackId: String, fromPlaylist playlistId: String) {
        try? engine.removeTracksFromPlaylist(playlistId: playlistId, trackIds: [trackId])
        reloadPlaylists()
    }

    public func moveCustomPlaylists(fromOffsets: IndexSet, toOffset: Int) {
        var systemLists = playlists.filter { $0.is_system }
        var customLists = playlists.filter { !$0.is_system }
        customLists.move(fromOffsets: fromOffsets, toOffset: toOffset)
        let orderedIds = customLists.map(\.id)
        systemLists.append(contentsOf: customLists)
        playlists = systemLists
        try? engine.reorderPlaylists(orderedIds: orderedIds)
    }

    public func movePlaylistTracks(fromOffsets: IndexSet, toOffset: Int) {
        var updated = currentPlaylistTracks
        updated.move(fromOffsets: fromOffsets, toOffset: toOffset)
        currentPlaylistTracks = updated
        try? engine.reorderPlaylistTracks(
            playlistId: selectedPlaylistId,
            orderedTrackIds: updated.map(\.id)
        )
    }

    public func toggleLove(_ track: MusicTrack) {
        guard let json = try? String(data: encoder.encode(track), encoding: .utf8) else { return }
        if let loved = try? engine.toggleLove(trackJson: json) {
            if loved {
                lovedTrackIds.insert(track.id)
                showToast("已收藏「\(track.name)」")
            } else {
                lovedTrackIds.remove(track.id)
                showToast("已取消收藏")
            }
            reloadPlaylists()
        }
    }

    public func importLocalFolder(_ path: String) {
        do {
            let count = try engine.importLocalFolder(folderPath: path, targetPlaylistId: selectedPlaylistId)
            reloadPlaylists()
            showToast("已导入 \(count) 首本地歌曲")
        } catch {
            showToast("导入本地音乐失败: \(error.localizedDescription)")
        }
    }

    public func reloadPlayHistory() {
        if let json = try? engine.playHistory(limit: 100),
           let list = try? decoder.decode([MusicTrack].self, from: Data(json.utf8)) {
            playHistory = list
        }
    }

    // ==================== User APIs ====================

    public func reloadUserApis() {
        Task {
            if let json = try? await engine.listUserApis(),
               let list = try? decoder.decode([UserApiInfo].self, from: Data(json.utf8)) {
                userApis = list
            }
        }
    }

    public func importUserApiScript(_ script: String) async {
        do {
            let json = try await engine.importUserApiScript(script: script)
            let info = try decoder.decode(UserApiInfo.self, from: Data(json.utf8))
            reloadUserApis()
            showToast("已导入并启用音源「\(info.name)」")
        } catch {
            showToast("导入音源失败: \(error.localizedDescription)")
        }
    }

    public func importUserApiUrl(_ url: String) async {
        do {
            let json = try await engine.importUserApiFromUrl(url: url)
            let info = try decoder.decode(UserApiInfo.self, from: Data(json.utf8))
            reloadUserApis()
            showToast("已在线导入音源「\(info.name)」")
        } catch {
            showToast("在线导入失败: \(error.localizedDescription)")
        }
    }

    public func activateUserApi(_ id: String) async {
        do {
            let json = try await engine.activateUserApi(id: id)
            let info = try decoder.decode(UserApiInfo.self, from: Data(json.utf8))
            reloadUserApis()
            showToast("已切换至音源「\(info.name)」")
        } catch {
            showToast("启用音源失败: \(error.localizedDescription)")
        }
    }

    public func deleteUserApi(_ id: String) async {
        try? await engine.deleteUserApi(id: id)
        reloadUserApis()
    }

    // ==================== Downloads & Dislikes ====================

    public func startDownload(_ track: MusicTrack, quality: Quality? = nil) {
        showToast("开始下载「\(track.name)」")
        Task {
            do {
                let json = try String(data: encoder.encode(track), encoding: .utf8)!
                _ = try await engine.startDownload(trackJson: json, preferredQuality: quality?.rawValue)
                reloadDownloads()
                showToast("下载完成「\(track.name)」")
            } catch {
                reloadDownloads()
                showToast("下载失败: \(error.localizedDescription)")
            }
        }
    }

    public func reloadDownloads() {
        if let json = try? engine.listDownloads(),
           let list = try? decoder.decode([DownloadTask].self, from: Data(json.utf8)) {
            downloads = list
        }
    }

    public func deleteDownload(_ id: String) {
        try? engine.deleteDownload(id: id)
        reloadDownloads()
    }

    public func addDislike(track: MusicTrack) {
        _ = try? engine.addDislike(name: track.name, singer: track.singer)
        reloadDislikes()
        searchTracks.removeAll(where: { $0.id == track.id })
        showToast("已拉黑「\(track.name)」")
    }

    public func reloadDislikes() {
        if let json = try? engine.listDislikes(),
           let list = try? decoder.decode([DislikeRule].self, from: Data(json.utf8)) {
            dislikeRules = list
        }
    }

    public func deleteDislike(_ id: Int64) {
        try? engine.deleteDislike(id: id)
        reloadDislikes()
    }

    // ==================== Settings & Sync ====================

    public func saveSettings() {
        guard let json = try? String(data: encoder.encode(settings), encoding: .utf8) else { return }
        do {
            try engine.updateSettings(settingsJson: json)
        } catch {
            showToast("保存设置失败: \(error.localizedDescription)")
        }
    }

    public func clearCaches() {
        try? engine.clearCaches()
        showToast("已清空歌词与音频链接缓存")
    }

    public var syncServerAddress: String?

    public func runSync(mode: String) async {
        do {
            let msg = try await engine.runSync(mode: mode)
            reloadPlaylists()
            showToast(msg)
        } catch {
            showToast("同步失败: \(error.localizedDescription)")
        }
    }

    public func startSyncServer(port: UInt16, authCode: String) async {
        do {
            let addr = try await engine.startSyncServer(port: port, authCode: authCode)
            syncServerAddress = addr
            showToast("局域网同步服务已启动：\(addr)")
        } catch {
            showToast("启动同步服务失败: \(error.localizedDescription)")
        }
    }

    public func stopSyncServer() {
        try? engine.stopSyncServer()
        syncServerAddress = nil
        showToast("已停止局域网同步服务")
    }

    public func importLegacyLxData(customDir: String? = nil) async {
        isImportingLegacy = true
        defer { isImportingLegacy = false }
        do {
            let json = try await engine.importLegacyLxData(legacyDir: customDir)
            let report = try decoder.decode(LegacyImportReport.self, from: Data(json.utf8))
            if let settingsJson = try? engine.getSettings(),
               let loaded = try? decoder.decode(AppSettings.self, from: Data(settingsJson.utf8)) {
                settings = loaded
            }
            reloadPlaylists()
            reloadUserApis()
            reloadDislikes()
            reloadSearchHistory()
            var summary = "迁移完成：\(report.playlists_imported) 个歌单、\(report.tracks_imported) 首歌曲、\(report.user_apis_imported) 个自定义音源"
            if let apiName = report.active_api_name {
                summary += "（已自动启用「\(apiName)」）"
            }
            showToast(summary)
        } catch {
            showToast("导入原版数据失败: \(error.localizedDescription)")
        }
    }

    public func backupToTarget(_ targetPayload: [String: Any]) async {
        isBackupBusy = true
        defer { isBackupBusy = false }
        do {
            let data = try JSONSerialization.data(withJSONObject: targetPayload)
            let json = String(data: data, encoding: .utf8)!
            let msg = try await engine.backupToTarget(targetJson: json)
            showToast(msg)
        } catch {
            showToast("备份失败: \(error.localizedDescription)")
        }
    }

    public func restoreFromTarget(_ targetPayload: [String: Any]) async {
        isBackupBusy = true
        defer { isBackupBusy = false }
        do {
            let data = try JSONSerialization.data(withJSONObject: targetPayload)
            let json = String(data: data, encoding: .utf8)!
            let resJson = try await engine.restoreFromTarget(targetJson: json)
            let summary = try decoder.decode(BackupRestoreSummary.self, from: Data(resJson.utf8))
            if let settingsJson = try? engine.getSettings(),
               let loaded = try? decoder.decode(AppSettings.self, from: Data(settingsJson.utf8)) {
                settings = loaded
            }
            reloadPlaylists()
            reloadUserApis()
            reloadDislikes()
            reloadSearchHistory()
            reloadPlayHistory()
            showToast("恢复成功：\(summary.playlists_restored) 个歌单、\(summary.tracks_restored) 首歌曲、\(summary.user_apis_restored) 个音源")
        } catch {
            showToast("恢复失败: \(error.localizedDescription)")
        }
    }
}
