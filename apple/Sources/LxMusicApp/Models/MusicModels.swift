import Foundation

public enum MusicSource: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case kw, kg, tx, wy, mg, local

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .kw: return "酷我音乐"
        case .kg: return "酷狗音乐"
        case .tx: return "QQ音乐"
        case .wy: return "网易云音乐"
        case .mg: return "咪咕音乐"
        case .local: return "本地音乐"
        }
    }

    public var shortTag: String {
        switch self {
        case .kw: return "KW"
        case .kg: return "KG"
        case .tx: return "QQ"
        case .wy: return "WY"
        case .mg: return "MG"
        case .local: return "本地"
        }
    }

    public static var onlineSources: [MusicSource] {
        [.kw, .kg, .tx, .wy, .mg]
    }
}

public enum Quality: String, Codable, CaseIterable, Identifiable, Hashable, Sendable {
    case mp3_128 = "128k"
    case mp3_320 = "320k"
    case flac = "flac"
    case flac24bit = "flac24bit"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .mp3_128: return "标准 128k"
        case .mp3_320: return "高品 320k"
        case .flac: return "无损 FLAC"
        case .flac24bit: return "Hi-Res 24bit"
        }
    }

    public var badgeText: String {
        switch self {
        case .mp3_128: return "128K"
        case .mp3_320: return "HQ"
        case .flac: return "SQ"
        case .flac24bit: return "HR"
        }
    }
}

public struct QualityOption: Codable, Hashable, Sendable {
    public let quality: Quality
    public let size: String?
    public let hash: String?
}

public struct MusicMeta: Codable, Hashable, Sendable {
    public let song_id: String
    public let album_id: String?
    public let album_name: String
    public let pic_url: String?
    public let qualities: [QualityOption]
    public let hash: String?
    public let album_audio_id: String?
    public let str_media_mid: String?
    public let album_mid: String?
    public let copyright_id: String?
    public let lrc_url: String?
    public let file_path: String?
    public let ext: String?
}

public struct MusicTrack: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let singer: String
    public let source: MusicSource
    public let interval: String?
    public let duration_secs: UInt32?
    public let meta: MusicMeta

    public var highestQualityBadge: String? {
        if meta.qualities.contains(where: { $0.quality == .flac24bit }) { return "HR" }
        if meta.qualities.contains(where: { $0.quality == .flac }) { return "SQ" }
        if meta.qualities.contains(where: { $0.quality == .mp3_320 }) { return "HQ" }
        return nil
    }
}

public struct SearchResult: Codable, Sendable {
    public let tracks: [MusicTrack]
    public let total: UInt32
    public let page: UInt32
    public let limit: UInt32
    public let all_page: UInt32
    public let source: String
}

public struct LeaderboardBoard: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let bang_id: String
    public let source: MusicSource
}

public struct LeaderboardDetail: Codable, Sendable {
    public let board: LeaderboardBoard
    public let tracks: [MusicTrack]
    public let total: UInt32
    public let page: UInt32
    public let limit: UInt32
}

public struct SongListTag: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let category: String
}

public struct SongListSummary: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let author: String
    public let cover_url: String?
    public let play_count: String?
    public let total: UInt32?
    public let description: String?
    public let source: MusicSource
}

public struct SongListPage: Codable, Sendable {
    public let lists: [SongListSummary]
    public let total: UInt32
    public let page: UInt32
    public let limit: UInt32
}

public struct SongListDetail: Codable, Sendable {
    public let info: SongListSummary
    public let tracks: [MusicTrack]
    public let total: UInt32
    public let page: UInt32
    public let limit: UInt32
}

public struct LyricWord: Codable, Hashable, Sendable {
    public let start_ms: UInt64
    public let duration_ms: UInt64
    public let text: String
}

public struct LyricLine: Codable, Identifiable, Hashable, Sendable {
    public var id: UInt64 { time_ms }
    public let time_ms: UInt64
    public let text: String
    public let translation: String?
    public let romaji: String?
    public let words: [LyricWord]
}

public struct LyricBundle: Codable, Sendable {
    public let raw_lyric: String
    public let raw_tlyric: String?
    public let raw_rlyric: String?
    public let raw_lxlyric: String?
    public let lines: [LyricLine]
}

public struct Playlist: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let is_system: Bool
    public let source: MusicSource?
    public let source_list_id: String?
    public let position: Int64
    public let track_count: UInt32
    public let updated_at: Int64
}

public struct UserApiSourceCap: Codable, Hashable, Sendable {
    public let source: String
    public let actions: [String]
    public let qualities: [String]
}

public struct UserApiInfo: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let description: String
    public let author: String
    public let homepage: String
    public let version: String
    public let enabled: Bool
    public let status_message: String?
    public let capabilities: [UserApiSourceCap]
}

public enum DownloadStatus: String, Codable, Sendable {
    case Pending, Downloading, Paused, Completed, Failed
}

public struct DownloadTask: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let track: MusicTrack
    public let quality: Quality
    public let status: DownloadStatus
    public let status_text: String
    public let downloaded_bytes: UInt64
    public let total_bytes: UInt64
    public let file_path: String
    public let created_at: Int64

    public var progress: Double {
        guard total_bytes > 0 else { return status == .Completed ? 1.0 : 0.0 }
        return min(1.0, Double(downloaded_bytes) / Double(total_bytes))
    }
}

public struct DislikeRule: Codable, Identifiable, Hashable, Sendable {
    public let id: Int64
    public let name: String?
    public let singer: String?
}

public struct ResolvedAudioUrl: Codable, Sendable {
    public let url: String
    public let quality: Quality
    public let source: MusicSource
    public let matched_track: MusicTrack?
    public let from_cache: Bool
}

public struct AppSettings: Codable, Sendable {
    public var preferred_quality: Quality
    public var auto_switch_source: Bool
    public var download_dir: String
    public var file_name_template: String
    public var write_metadata_tags: Bool
    public var embed_lyric_in_file: Bool
    public var max_concurrent_downloads: UInt32
    public var proxy_url: String?
    public var active_user_api_id: String?
    public var sync_server_url: String?
    public var sync_auth_code: String?
    public var theme_id: String
    public var desktop_lyric_enabled: Bool
    public var desktop_lyric_locked: Bool
    public var desktop_lyric_font_size: Float
    public var show_translation: Bool
    public var show_romaji: Bool
    public var extra: [String: String]
}

public struct LegacyImportReport: Codable, Sendable {
    public let playlists_imported: UInt32
    public let tracks_imported: UInt32
    public let user_apis_imported: UInt32
    public let dislikes_imported: UInt32
    public let settings_imported: Bool
    public let active_api_name: String?
}

public struct BackupRestoreSummary: Codable, Sendable {
    public let playlists_restored: UInt32
    public let tracks_restored: UInt32
    public let user_apis_restored: UInt32
    public let dislikes_restored: UInt32
    public let settings_restored: Bool
}

public enum PlayMode: String, CaseIterable, Identifiable {
    case listLoop = "列表循环"
    case singleLoop = "单曲循环"
    case shuffle = "随机播放"
    case order = "顺序播放"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .listLoop: return "repeat"
        case .singleLoop: return "repeat.1"
        case .shuffle: return "shuffle"
        case .order: return "arrow.right.to.line"
        }
    }

    public func next() -> PlayMode {
        let all = Self.allCases
        let idx = all.firstIndex(of: self) ?? 0
        return all[(idx + 1) % all.count]
    }
}
