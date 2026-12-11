import AVFoundation
import Foundation
import MediaPlayer
import Observation
#if os(macOS)
import AppKit
#elseif os(iOS)
import UIKit
#endif

private struct PlaybackSessionSnapshot: Codable {
    let queue: [MusicTrack]
    let currentTrackId: String?
    let currentIndex: Int
    let currentTime: Double
    let duration: Double
    let playModeRaw: String
    let volume: Float
}

@MainActor
@Observable
public final class AudioPlayer {
    public var currentTrack: MusicTrack?
    public var resolvedSource: MusicSource?
    public var resolvedQuality: Quality?
    public var queue: [MusicTrack] = []
    public var currentIndex: Int = -1

    public var isPlaying: Bool = false
    public var isLoading: Bool = false
    public var currentTime: Double = 0
    public var duration: Double = 0
    public var volume: Float = 0.85 {
        didSet {
            player?.volume = volume
            saveSessionState()
        }
    }
    public var playbackRate: Float = 1.0 {
        didSet {
            if isPlaying { player?.rate = playbackRate }
        }
    }
    public var playMode: PlayMode = .listLoop {
        didSet { saveSessionState() }
    }

    public var lyricBundle: LyricBundle?
    public var currentLyricIndex: Int = -1
    public var currentLyricText: String = ""
    public var currentTranslationText: String = ""
    /// Lyric timing offset in milliseconds (>0 = lyrics appear earlier, <0 = later).
    public var lyricOffsetMs: Double = 0
    public var errorBanner: String?

    // Sleep Timer
    public var sleepTimerEndDate: Date?
    public var sleepTimerRemainingSeconds: Int = 0
    public var sleepTimerStopAfterTrack: Bool = false
    public var sleepTimerFinishCurrentTrack: Bool = true
    private var sleepTimerTask: Task<Void, Never>?
    private var playRequestToken: UInt64 = 0

    public var isSleepTimerActive: Bool {
        sleepTimerEndDate != nil || sleepTimerStopAfterTrack
    }

    public var sleepTimerBadgeText: String? {
        if sleepTimerEndDate != nil {
            let secs = max(0, sleepTimerRemainingSeconds)
            let h = secs / 3600
            let m = (secs % 3600) / 60
            let s = secs % 60
            if h > 0 {
                return String(format: "%d:%02d:%02d", h, m, s)
            }
            return String(format: "%02d:%02d", m, s)
        }
        if sleepTimerStopAfterTrack {
            return "1♪"
        }
        return nil
    }

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?
    private var pendingResumeTime: Double?
    private var isSeeking: Bool = false
    private var seekToken: UInt64 = 0
    private var lastSavedTimeMark: Double = -10
    private var isRestoring = false

    private let sessionFileURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("LXMusicMe", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("playback_state.json")
    }()

    public var onRequestResolveUrl: ((MusicTrack, Quality?) async throws -> ResolvedAudioUrl)?
    public var onRequestLyric: ((MusicTrack) async -> LyricBundle?)?
    public var onTrackStarted: ((MusicTrack) -> Void)?
    public var onSleepTimerTriggered: (() -> Void)?

    public init() {
        configureAudioSession()
        configureRemoteCommands()
        restoreSessionState()
        #if os(macOS)
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.saveSessionState()
            }
        }
        #elseif os(iOS)
        NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.saveSessionState()
            }
        }
        #endif
    }

    private func configureAudioSession() {
        #if os(iOS)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {
            print("AVAudioSession error: \(error)")
        }
        #endif
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.resume() }
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.pause() }
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in self?.togglePlayPause() }
            return .success
        }
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in await self?.playNext() }
            return .success
        }
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in await self?.playPrevious() }
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let posEvent = event as? MPChangePlaybackPositionCommandEvent else {
                return .commandFailed
            }
            Task { @MainActor in self?.seek(to: posEvent.positionTime) }
            return .success
        }
    }

    public func play(track: MusicTrack, inQueue newQueue: [MusicTrack]? = nil, quality: Quality? = nil, startAt: Double? = nil) async {
        // Immediately stop the previous track so it never keeps playing while the new track resolves
        playRequestToken &+= 1
        let reqToken = playRequestToken
        player?.pause()
        cleanupObservers()
        player = nil
        isPlaying = false

        if let q = newQueue, !q.isEmpty {
            queue = q
            currentIndex = q.firstIndex(where: { $0.id == track.id }) ?? 0
        } else if let idx = queue.firstIndex(where: { $0.id == track.id }) {
            currentIndex = idx
        } else {
            queue.insert(track, at: 0)
            currentIndex = 0
        }

        currentTrack = track
        pendingResumeTime = startAt
        currentTime = startAt ?? 0
        duration = Double(track.duration_secs ?? 0)
        lastSavedTimeMark = -10
        isLoading = true
        errorBanner = nil
        lyricBundle = nil
        currentLyricIndex = -1
        lyricOffsetMs = 0
        currentLyricText = "\(track.name) - \(track.singer)"
        currentTranslationText = ""
        updateNowPlayingInfo()
        saveSessionState()

        // Fetch lyrics concurrently
        Task {
            if let fetched = await onRequestLyric?(track) {
                if self.playRequestToken == reqToken && self.currentTrack?.id == track.id {
                    self.lyricBundle = fetched
                    self.updateLyricCursor(ms: UInt64(max(0, self.currentTime * 1000)))
                }
            }
        }

        do {
            guard let resolver = onRequestResolveUrl else { return }
            let resolved = try await resolver(track, quality)
            guard playRequestToken == reqToken else { return }

            resolvedSource = resolved.source
            resolvedQuality = resolved.quality

            let url: URL
            if resolved.url.hasPrefix("file://") {
                let rawPath = String(resolved.url.dropFirst("file://".count))
                url = URL(fileURLWithPath: rawPath)
            } else if let remote = URL(string: resolved.url) {
                url = remote
            } else {
                throw NSError(domain: "AudioPlayer", code: -1, userInfo: [NSLocalizedDescriptionKey: "无效的音频链接"])
            }

            startPlayback(url: url, track: track)
            onTrackStarted?(track)
        } catch {
            guard playRequestToken == reqToken else { return }
            isLoading = false
            isPlaying = false
            errorBanner = error.localizedDescription
        }
    }

    /// Preload lyrics for a restored track before playback starts (e.g. on launch or when opening NowPlayingView).
    public func preloadLyricIfNeeded() async {
        guard lyricBundle == nil, let track = currentTrack else { return }
        let trackId = track.id
        if let fetched = await onRequestLyric?(track) {
            if self.currentTrack?.id == trackId && self.lyricBundle == nil {
                self.lyricBundle = fetched
                self.updateLyricCursor(ms: UInt64(max(0, self.currentTime * 1000)))
            }
        }
    }

    private func startPlayback(url: URL, track: MusicTrack) {
        cleanupObservers()
        let asset = AVURLAsset(
            url: url,
            options: [AVURLAssetPreferPreciseDurationAndTimingKey: true]
        )
        let item = AVPlayerItem(asset: asset)
        let avPlayer = AVPlayer(playerItem: item)
        avPlayer.volume = volume
        self.player = avPlayer

        let resumeAt = pendingResumeTime
        pendingResumeTime = nil
        let needsDeferredResumeSeek = (resumeAt ?? 0) > 0.5
        if needsDeferredResumeSeek {
            isSeeking = true
            isLoading = true
        } else {
            isSeeking = false
        }

        var handledReady = false
        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] observedItem, _ in
            switch observedItem.status {
            case .readyToPlay:
                guard !handledReady else { return }
                handledReady = true
                Task { @MainActor [weak self] in
                    guard let self, self.player === avPlayer else { return }
                    let itemDur = observedItem.duration.seconds
                    if itemDur.isFinite && itemDur > 0 {
                        self.duration = itemDur
                    }
                    if needsDeferredResumeSeek, let target = resumeAt {
                        let clampedTarget: Double
                        if itemDur.isFinite && itemDur > 1.0 {
                            clampedTarget = min(target, itemDur - 0.5)
                        } else {
                            clampedTarget = target
                        }
                        self.seekToken &+= 1
                        let token = self.seekToken
                        let cm = CMTime(seconds: max(0, clampedTarget), preferredTimescale: 600)
                        avPlayer.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
                            Task { @MainActor [weak self] in
                                guard let self, self.player === avPlayer, self.seekToken == token else { return }
                                self.isSeeking = false
                                let actual = avPlayer.currentTime().seconds
                                if actual.isFinite && actual >= 0 {
                                    self.currentTime = actual
                                    self.updateLyricCursor(ms: UInt64(actual * 1000))
                                }
                                avPlayer.play()
                                if self.playbackRate != 1.0 {
                                    avPlayer.rate = self.playbackRate
                                }
                                self.isLoading = false
                                self.isPlaying = true
                                self.updateNowPlayingInfo()
                                self.saveSessionState()
                            }
                        }
                    }
                }
            case .failed:
                let errMsg = observedItem.error?.localizedDescription ?? "音频流解码失败"
                Task { @MainActor [weak self] in
                    guard let self, self.player === avPlayer else { return }
                    self.isSeeking = false
                    self.isLoading = false
                    self.isPlaying = false
                    self.errorBanner = "播放失败: \(errMsg)"
                }
            default:
                break
            }
        }

        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            let secs = time.seconds
            Task { @MainActor [weak self] in
                guard let self, self.player === avPlayer else { return }
                if !self.isSeeking && secs.isFinite && secs >= 0 {
                    self.currentTime = secs
                    self.updateLyricCursor(ms: UInt64(secs * 1000))
                    if abs(secs - self.lastSavedTimeMark) >= 5.0 {
                        self.lastSavedTimeMark = secs
                        self.saveSessionState()
                    }
                }
                if let dur = self.player?.currentItem?.duration.seconds, dur.isFinite && dur > 0 {
                    self.duration = dur
                } else if let metaDur = track.duration_secs {
                    self.duration = Double(metaDur)
                }
                self.updateNowPlayingInfo()
                self.checkSleepTimerTick()
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.player === avPlayer else { return }
                await self.handleTrackEnded()
            }
        }

        if !needsDeferredResumeSeek {
            avPlayer.play()
            if playbackRate != 1.0 {
                avPlayer.rate = playbackRate
            }
            isLoading = false
            isPlaying = true
            updateNowPlayingInfo()
            saveSessionState()
        }
    }

    public func togglePlayPause() {
        if isPlaying { pause() } else { resume() }
    }

    public func pause() {
        player?.pause()
        isPlaying = false
        updateNowPlayingInfo()
        saveSessionState()
    }

    public func resume() {
        guard let player else {
            if let track = currentTrack {
                let resumeAt = currentTime > 0.5 ? currentTime : nil
                Task { await play(track: track, startAt: resumeAt) }
            }
            return
        }
        player.play()
        if playbackRate != 1.0 {
            player.rate = playbackRate
        }
        isPlaying = true
        updateNowPlayingInfo()
    }

    public func seek(to seconds: Double) {
        let clamped = max(0, min(seconds, duration))
        currentTime = clamped
        updateLyricCursor(ms: UInt64(clamped * 1000))
        updateNowPlayingInfo()
        saveSessionState()

        guard let activePlayer = player else { return }
        isSeeking = true
        seekToken &+= 1
        let token = seekToken
        let cm = CMTime(seconds: clamped, preferredTimescale: 600)
        activePlayer.seek(to: cm, toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.player === activePlayer, self.seekToken == token else { return }
                self.isSeeking = false
                let actual = activePlayer.currentTime().seconds
                if actual.isFinite && actual >= 0 {
                    self.currentTime = actual
                    self.updateLyricCursor(ms: UInt64(actual * 1000))
                }
            }
        }
    }

    public func saveSessionState() {
        guard !isRestoring else { return }
        let snap = PlaybackSessionSnapshot(
            queue: queue,
            currentTrackId: currentTrack?.id,
            currentIndex: currentIndex,
            currentTime: currentTime,
            duration: duration,
            playModeRaw: playMode.rawValue,
            volume: volume
        )
        if let data = try? JSONEncoder().encode(snap) {
            try? data.write(to: sessionFileURL, options: .atomic)
        }
    }

    private func restoreSessionState() {
        guard let data = try? Data(contentsOf: sessionFileURL),
              let snap = try? JSONDecoder().decode(PlaybackSessionSnapshot.self, from: data)
        else { return }
        isRestoring = true
        defer { isRestoring = false }

        queue = snap.queue
        currentIndex = snap.currentIndex
        if let tid = snap.currentTrackId,
           let found = snap.queue.first(where: { $0.id == tid }) {
            currentTrack = found
        } else if snap.currentIndex >= 0 && snap.currentIndex < snap.queue.count {
            currentTrack = snap.queue[snap.currentIndex]
        }
        currentTime = snap.currentTime
        duration = snap.duration
        if let mode = PlayMode(rawValue: snap.playModeRaw) {
            playMode = mode
        }
        volume = snap.volume
        if let track = currentTrack {
            currentLyricText = "\(track.name) - \(track.singer)"
        }
    }

    public func playNext() async {
        guard !queue.isEmpty else { return }
        switch playMode {
        case .singleLoop:
            if let track = currentTrack {
                seek(to: 0)
                resume()
                _ = track
            }
        case .shuffle:
            let nextIdx = Int.random(in: 0..<queue.count)
            currentIndex = nextIdx
            await play(track: queue[nextIdx])
        case .listLoop:
            let nextIdx = (currentIndex + 1) % queue.count
            currentIndex = nextIdx
            await play(track: queue[nextIdx])
        case .order:
            let nextIdx = currentIndex + 1
            if nextIdx < queue.count {
                currentIndex = nextIdx
                await play(track: queue[nextIdx])
            } else {
                pause()
            }
        }
    }

    public func playPrevious() async {
        guard !queue.isEmpty else { return }
        if currentTime > 3 {
            seek(to: 0)
            return
        }
        let prevIdx = (currentIndex - 1 + queue.count) % queue.count
        currentIndex = prevIdx
        await play(track: queue[prevIdx])
    }

    private func handleTrackEnded() async {
        if sleepTimerStopAfterTrack {
            sleepTimerStopAfterTrack = false
            sleepTimerEndDate = nil
            sleepTimerRemainingSeconds = 0
            sleepTimerTask?.cancel()
            sleepTimerTask = nil
            pause()
            onSleepTimerTriggered?()
            return
        }
        if playMode == .singleLoop {
            seek(to: 0)
            resume()
        } else {
            await playNext()
        }
    }

    // ==================== Sleep Timer ====================

    public func startSleepTimer(minutes: Int) {
        let clamped = max(1, min(minutes, 720))
        sleepTimerStopAfterTrack = false
        let end = Date().addingTimeInterval(TimeInterval(clamped * 60))
        sleepTimerEndDate = end
        sleepTimerRemainingSeconds = clamped * 60
        restartSleepTimerLoop()
    }

    public func setSleepTimerAfterCurrentTrack() {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        sleepTimerEndDate = nil
        sleepTimerRemainingSeconds = 0
        sleepTimerStopAfterTrack = true
    }

    public func cancelSleepTimer() {
        sleepTimerTask?.cancel()
        sleepTimerTask = nil
        sleepTimerEndDate = nil
        sleepTimerRemainingSeconds = 0
        sleepTimerStopAfterTrack = false
    }

    private func restartSleepTimerLoop() {
        sleepTimerTask?.cancel()
        sleepTimerTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.checkSleepTimerTick()
                if self.sleepTimerEndDate == nil {
                    return
                }
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func checkSleepTimerTick() {
        guard let end = sleepTimerEndDate else { return }
        let rem = Int(ceil(end.timeIntervalSinceNow))
        if rem <= 0 {
            sleepTimerEndDate = nil
            sleepTimerRemainingSeconds = 0
            sleepTimerTask?.cancel()
            sleepTimerTask = nil
            if sleepTimerFinishCurrentTrack && isPlaying && currentTrack != nil {
                sleepTimerStopAfterTrack = true
            } else {
                pause()
                onSleepTimerTriggered?()
            }
        } else {
            sleepTimerRemainingSeconds = rem
        }
    }

    public func adjustLyricOffset(by deltaMs: Double) {
        lyricOffsetMs = max(-30_000, min(30_000, lyricOffsetMs + deltaMs))
        updateLyricCursor(ms: UInt64(max(0, currentTime * 1000)))
    }

    public func resetLyricOffset() {
        lyricOffsetMs = 0
        updateLyricCursor(ms: UInt64(max(0, currentTime * 1000)))
    }

    private func updateLyricCursor(ms: UInt64) {
        guard let lines = lyricBundle?.lines, !lines.isEmpty else { return }
        let effectiveMs = UInt64(max(0.0, Double(ms) + lyricOffsetMs))
        var idx = -1
        for (i, line) in lines.enumerated() {
            if line.time_ms <= effectiveMs {
                idx = i
            } else {
                break
            }
        }
        if idx != currentLyricIndex {
            currentLyricIndex = idx
            if idx >= 0 && idx < lines.count {
                currentLyricText = lines[idx].text
                currentTranslationText = lines[idx].translation ?? ""
            } else if let track = currentTrack {
                currentLyricText = "\(track.name) - \(track.singer)"
                currentTranslationText = ""
            }
        }
    }

    private func updateNowPlayingInfo() {
        guard let track = currentTrack else { return }
        let info: [String: Any] = [
            MPMediaItemPropertyTitle: track.name,
            MPMediaItemPropertyArtist: track.singer,
            MPMediaItemPropertyAlbumTitle: track.meta.album_name,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: currentTime,
            MPMediaItemPropertyPlaybackDuration: duration,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? Double(playbackRate) : 0.0,
        ]
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    private func cleanupObservers() {
        isSeeking = false
        seekToken &+= 1
        statusObservation?.invalidate()
        statusObservation = nil
        if let obs = timeObserver, let p = player {
            p.removeTimeObserver(obs)
        }
        timeObserver = nil
        if let end = endObserver {
            NotificationCenter.default.removeObserver(end)
        }
        endObserver = nil
    }
}
