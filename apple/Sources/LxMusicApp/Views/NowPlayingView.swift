import SwiftUI
#if os(macOS)
import AppKit
#endif

public struct NowPlayingView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    @State private var showLyricsOnMobile = false
    @State private var showSleepTimer = false
    #if os(macOS)
    @State private var keyMonitor: Any?
    #endif

    public var body: some View {
        @Bindable var state = appState
        let player = appState.player

        VStack(spacing: 0) {
            topBar(state: state, player: player)

            #if os(iOS)
            mobileMainContent(state: state, player: player)
            #else
            desktopMainContent(state: state, player: player)
            #endif

            bottomControls(player: player)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                LinearGradient(
                    colors: appState.theme.gradientColors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if let picUrl = player.currentTrack?.meta.pic_url.flatMap(URL.init) {
                    AsyncImage(url: picUrl) { phase in
                        if case .success(let img) = phase {
                            img.resizable()
                                .scaledToFill()
                                .blur(radius: 65)
                                .opacity(0.32)
                        }
                    }
                }
            }
            .clipped()
            .allowsHitTesting(false)
            .ignoresSafeArea()
        }
        .task {
            await player.preloadLyricIfNeeded()
        }
        #if os(macOS)
        .onAppear {
            if keyMonitor == nil {
                keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                    if flags == .command && event.charactersIgnoringModifiers?.lowercased() == "w" {
                        DispatchQueue.main.async {
                            appState.showNowPlaying = false
                            dismiss()
                        }
                        return nil
                    }
                    return event
                }
            }
        }
        .onDisappear {
            if let monitor = keyMonitor {
                NSEvent.removeMonitor(monitor)
                keyMonitor = nil
            }
        }
        #endif
        .sheet(isPresented: $showSleepTimer) {
            SleepTimerView()
                .environment(appState)
                #if os(iOS)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                #endif
        }
    }

    private func topBar(state: AppState, player: AudioPlayer) -> some View {
        HStack(spacing: 10) {
            Button {
                appState.showNowPlaying = false
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 14, weight: .bold))
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.18))
                    .clipShape(Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .keyboardShortcut(.escape, modifiers: [])
            .help("\(appState.strings.closeNowPlaying) (Esc / ⌘W)")

            Spacer(minLength: 4)

            if let track = player.currentTrack {
                VStack(spacing: 2) {
                    Text(track.name)
                        .font(.headline)
                        .lineLimit(1)
                    Text("\(track.singer) · \(player.resolvedSource?.displayName ?? track.source.displayName)")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Button {
                    state.settings.show_translation.toggle()
                    appState.saveSettings()
                } label: {
                    Text(appState.strings.transBadgeShort)
                        .font(.caption.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(state.settings.show_translation ? appState.theme.accent : .white.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help(appState.strings.toggleTranslation)

                Button {
                    state.settings.show_romaji.toggle()
                    appState.saveSettings()
                } label: {
                    Text(appState.strings.romajiBadgeShort)
                        .font(.caption.bold())
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(state.settings.show_romaji ? appState.theme.accent : .white.opacity(0.15))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help(appState.strings.toggleRomaji)
            }
        }
        .foregroundStyle(.white)
        #if os(iOS)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        #else
        .padding()
        #endif
    }

    #if os(iOS)
    private func mobileMainContent(state: AppState, player: AudioPlayer) -> some View {
        VStack(spacing: 12) {
            // Segmented pill to switch between Cover & Lyrics
            HStack(spacing: 4) {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showLyricsOnMobile = false }
                } label: {
                    Text(appState.strings.coverTab)
                        .font(.caption.weight(showLyricsOnMobile ? .regular : .semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(!showLyricsOnMobile ? .white.opacity(0.22) : Color.clear)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { showLyricsOnMobile = true }
                } label: {
                    Text(appState.strings.lyricsTab)
                        .font(.caption.weight(showLyricsOnMobile ? .semibold : .regular))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(showLyricsOnMobile ? .white.opacity(0.22) : Color.clear)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(.white)
            .padding(3)
            .background(.white.opacity(0.10))
            .clipShape(Capsule())

            if showLyricsOnMobile {
                VStack(spacing: 8) {
                    lyricsScrollView(state: state, player: player, centered: true)
                    lyricOffsetBar(player: player)
                }
                .padding(.horizontal, 12)
                .frame(maxHeight: .infinity)
            } else {
                GeometryReader { geo in
                    let coverSize = min(geo.size.width - 64, geo.size.height - 108, 240)
                    VStack(spacing: 14) {
                        Spacer(minLength: 4)

                        coverArtwork(player: player, size: max(150, coverSize))
                            .onTapGesture {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    showLyricsOnMobile = true
                                }
                            }

                        // Single-line active lyric preview (tap to open full lyrics)
                        Text(player.currentLyricText.isEmpty ? appState.strings.noLyrics : player.currentLyricText)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.82))
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 20)
                            .onTapGesture {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    showLyricsOnMobile = true
                                }
                            }

                        actionPillsRow(player: player)

                        Spacer(minLength: 4)
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
    #endif

    #if os(macOS)
    private func desktopMainContent(state: AppState, player: AudioPlayer) -> some View {
        HStack(spacing: 32) {
            // Left Cover & Quality/Speed/SleepTimer
            VStack(spacing: 16) {
                coverArtwork(player: player, size: 260)
                actionPillsRow(player: player)
                lyricOffsetBar(player: player)
            }
            .frame(maxWidth: 300)

            // Right Synchronized Lyrics
            lyricsScrollView(state: state, player: player, centered: false)
        }
        .padding(.horizontal, 28)
        .frame(maxHeight: .infinity)
    }
    #endif

    private func coverArtwork(player: AudioPlayer, size: CGFloat) -> some View {
        AsyncImage(url: player.currentTrack?.meta.pic_url.flatMap(URL.init)) { phase in
            switch phase {
            case .success(let img):
                img.resizable().scaledToFill()
            default:
                ZStack {
                    RoundedRectangle(cornerRadius: 18)
                        .fill(.white.opacity(0.1))
                    Image(systemName: "music.note")
                        .font(.system(size: 50))
                        .foregroundStyle(.white.opacity(0.5))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
    }

    private func actionPillsRow(player: AudioPlayer) -> some View {
        HStack(spacing: 10) {
            // Quality switcher
            Menu {
                ForEach(Quality.allCases) { q in
                    Button(q.displayName) {
                        if let track = player.currentTrack {
                            Task { await player.play(track: track, quality: q) }
                        }
                    }
                }
            } label: {
                Label(player.resolvedQuality?.badgeText ?? appState.strings.qualityLabel, systemImage: "hifispeaker.fill")
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.14))
                    .clipShape(Capsule())
            }
            #if os(macOS)
            .menuStyle(.borderlessButton)
            #endif
            .help(appState.strings.switchQuality)

            // Playback Rate
            Menu {
                ForEach([Float(0.75), 1.0, 1.25, 1.5, 2.0], id: \.self) { rate in
                    Button(String(format: "%.2gx", rate)) {
                        player.playbackRate = rate
                    }
                }
            } label: {
                Text(String(format: "%.2gx", player.playbackRate))
                    .font(.caption.monospacedDigit())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.14))
                    .clipShape(Capsule())
            }
            #if os(macOS)
            .menuStyle(.borderlessButton)
            #endif
            .help(appState.strings.playbackSpeed)

            // Sleep Timer
            Button {
                showSleepTimer = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: player.isSleepTimerActive ? "moon.zzz.fill" : "moon.zzz")
                    Text(player.sleepTimerBadgeText ?? appState.strings.sleepTimer)
                }
                .font(.caption.monospacedDigit())
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(player.isSleepTimerActive ? appState.theme.accent.opacity(0.45) : .white.opacity(0.14))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .help(appState.strings.sleepTimer)
        }
        .foregroundStyle(.white)
    }

    private func lyricOffsetBar(player: AudioPlayer) -> some View {
        HStack(spacing: 6) {
            Button {
                player.adjustLyricOffset(by: -500)
            } label: {
                Text("-0.5s")
                    .font(.caption2.monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.white.opacity(0.14))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .help(appState.strings.lyricDelay)

            Button {
                player.resetLyricOffset()
            } label: {
                let sec = player.lyricOffsetMs / 1000.0
                Text(sec == 0 ? appState.strings.lyricSync : String(format: "%+.1fs", sec))
                    .font(.caption2.monospacedDigit())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(sec == 0 ? .white.opacity(0.10) : appState.theme.accent.opacity(0.32))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .help(appState.strings.lyricOffsetReset)

            Button {
                player.adjustLyricOffset(by: 500)
            } label: {
                Text("+0.5s")
                    .font(.caption2.monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.white.opacity(0.14))
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .help(appState.strings.lyricAdvance)
        }
        .foregroundStyle(.white)
    }

    private func scrollToActiveLyric(proxy: ScrollViewProxy, index: Int, lineCount: Int, animated: Bool) {
        guard index >= 0 && index < lineCount else { return }
        if animated {
            withAnimation(.easeInOut(duration: 0.35)) {
                proxy.scrollTo(index, anchor: .center)
            }
        } else {
            proxy.scrollTo(index, anchor: .center)
        }
    }

    private func lyricsScrollView(state: AppState, player: AudioPlayer, centered: Bool) -> some View {
        let lines = player.lyricBundle?.lines ?? []
        return ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                if !lines.isEmpty {
                    VStack(alignment: centered ? .center : .leading, spacing: 16) {
                        Spacer().frame(height: centered ? 48 : 80)
                        ForEach(Array(lines.enumerated()), id: \.offset) { idx, line in
                            let isActive = idx == player.currentLyricIndex
                            VStack(alignment: centered ? .center : .leading, spacing: 4) {
                                Text(line.text)
                                    .font(isActive ? (centered ? .title3.bold() : .title2.bold()) : (centered ? .body : .title3))
                                    .foregroundStyle(isActive ? .white : .white.opacity(0.45))
                                    .multilineTextAlignment(centered ? .center : .leading)

                                if state.settings.show_translation, let trans = line.translation {
                                    Text(trans)
                                        .font(.subheadline)
                                        .foregroundStyle(isActive ? .white.opacity(0.88) : .white.opacity(0.32))
                                        .multilineTextAlignment(centered ? .center : .leading)
                                }

                                if state.settings.show_romaji, let roma = line.romaji {
                                    Text(roma)
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(isActive ? 0.72 : 0.25))
                                        .multilineTextAlignment(centered ? .center : .leading)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
                            .id(idx)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                let targetSecs = max(0.0, (Double(line.time_ms) - player.lyricOffsetMs) / 1000.0)
                                player.seek(to: targetSecs)
                            }
                            .pointingHandCursor()
                        }
                        Spacer().frame(height: centered ? 80 : 160)
                    }
                    .padding(.horizontal)
                } else {
                    VStack {
                        Spacer().frame(height: centered ? 80 : 140)
                        Text(appState.strings.noLyrics)
                            .font(.title3)
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .onAppear {
                let target = player.currentLyricIndex
                let count = lines.count
                scrollToActiveLyric(proxy: proxy, index: target, lineCount: count, animated: false)
                DispatchQueue.main.async {
                    let latest = player.currentLyricIndex
                    let latestCount = player.lyricBundle?.lines.count ?? 0
                    scrollToActiveLyric(proxy: proxy, index: latest, lineCount: latestCount, animated: false)
                }
            }
            .onChange(of: player.currentLyricIndex) { _, newIdx in
                scrollToActiveLyric(proxy: proxy, index: newIdx, lineCount: player.lyricBundle?.lines.count ?? 0, animated: true)
            }
            .onChange(of: lines.count) { _, newCount in
                DispatchQueue.main.async {
                    scrollToActiveLyric(proxy: proxy, index: player.currentLyricIndex, lineCount: newCount, animated: false)
                }
            }
            .onChange(of: player.currentTrack?.id) { _, _ in
                DispatchQueue.main.async {
                    scrollToActiveLyric(proxy: proxy, index: player.currentLyricIndex, lineCount: player.lyricBundle?.lines.count ?? 0, animated: false)
                }
            }
        }
    }

    private func bottomControls(player: AudioPlayer) -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Text(formatTime(player.currentTime))
                    .font(.caption.monospacedDigit())
                StyledSlider(
                    value: Binding(
                        get: { player.currentTime },
                        set: { player.seek(to: $0) }
                    ),
                    in: 0...max(1, player.duration),
                    tint: appState.theme.accent,
                    trackColor: .white.opacity(0.24)
                )
                Text(formatTime(player.duration))
                    .font(.caption.monospacedDigit())
            }
            .foregroundStyle(.white.opacity(0.8))

            #if os(iOS)
            HStack {
                Button { player.playMode = player.playMode.next() } label: {
                    Image(systemName: player.playMode.iconName)
                        .font(.system(size: 18))
                        .frame(width: 36, height: 36)
                }
                Spacer()
                Button { Task { await player.playPrevious() } } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 20))
                        .frame(width: 40, height: 40)
                }
                Spacer()
                Button { player.togglePlayPause() } label: {
                    Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 52))
                }
                Spacer()
                Button { Task { await player.playNext() } } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 20))
                        .frame(width: 40, height: 40)
                }
                Spacer()
                if let track = player.currentTrack {
                    Button { appState.toggleLove(track) } label: {
                        Image(systemName: appState.lovedTrackIds.contains(track.id) ? "heart.fill" : "heart")
                            .font(.system(size: 18))
                            .frame(width: 36, height: 36)
                            .foregroundStyle(appState.lovedTrackIds.contains(track.id) ? .pink : .white)
                    }
                } else {
                    Color.clear.frame(width: 36, height: 36)
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.white)
            #else
            HStack(spacing: 24) {
                Button { player.playMode = player.playMode.next() } label: {
                    Image(systemName: player.playMode.iconName)
                        .font(.system(size: AppIconSize.nowPlayingControl))
                        .frame(width: AppIconSize.nowPlayingControlBox, height: AppIconSize.nowPlayingControlBox)
                        .contentShape(Rectangle())
                }
                .help(appState.strings.playModeName(player.playMode))

                Button { Task { await player.playPrevious() } } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: AppIconSize.nowPlayingControl))
                        .frame(width: AppIconSize.nowPlayingControlBox, height: AppIconSize.nowPlayingControlBox)
                        .contentShape(Rectangle())
                }
                .help("\(appState.strings.previousTrack) (⌘←)")

                Button { player.togglePlayPause() } label: {
                    Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: AppIconSize.nowPlayingPrimary))
                        .contentShape(Circle())
                }
                .help("\(player.isPlaying ? appState.strings.pause : appState.strings.play) (⌘Space)")

                Button { Task { await player.playNext() } } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: AppIconSize.nowPlayingControl))
                        .frame(width: AppIconSize.nowPlayingControlBox, height: AppIconSize.nowPlayingControlBox)
                        .contentShape(Rectangle())
                }
                .help("\(appState.strings.nextTrack) (⌘→)")

                if let track = player.currentTrack {
                    let loved = appState.lovedTrackIds.contains(track.id)
                    Button { appState.toggleLove(track) } label: {
                        Image(systemName: loved ? "heart.fill" : "heart")
                            .font(.system(size: AppIconSize.nowPlayingControl))
                            .frame(width: AppIconSize.nowPlayingControlBox, height: AppIconSize.nowPlayingControlBox)
                            .foregroundStyle(loved ? .pink : .white)
                            .contentShape(Rectangle())
                    }
                    .help(loved ? appState.strings.unfavorite : appState.strings.favorite)
                }
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .foregroundStyle(.white)
            #endif
        }
        #if os(iOS)
        .padding(.horizontal, 20)
        .padding(.bottom, 18)
        #else
        .padding(.horizontal, 36)
        .padding(.bottom, 26)
        #endif
    }

    private func formatTime(_ secs: Double) -> String {
        guard secs.isFinite && secs >= 0 else { return "00:00" }
        let total = Int(secs)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
