import SwiftUI

public struct NowPlayingView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    public var body: some View {
        @Bindable var state = appState
        let player = appState.player

        VStack(spacing: 0) {
                // Top Bar
                HStack {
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
                    .help("关闭播放页 (Esc)")

                    Spacer()

                    if let track = player.currentTrack {
                        VStack(spacing: 2) {
                            Text(track.name)
                                .font(.headline)
                                .lineLimit(1)
                            Text("\(track.singer) · \(player.resolvedSource?.displayName ?? track.source.displayName)")
                                .font(.caption)
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        Button {
                            state.settings.show_translation.toggle()
                            appState.saveSettings()
                        } label: {
                            Text("译")
                                .font(.caption.bold())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(state.settings.show_translation ? appState.theme.accent : .white.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                        }
                        .buttonStyle(.plain)

                        Button {
                            state.settings.show_romaji.toggle()
                            appState.saveSettings()
                        } label: {
                            Text("音")
                                .font(.caption.bold())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(state.settings.show_romaji ? appState.theme.accent : .white.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .foregroundStyle(.white)
                .padding()

                // Main Split: Cover + Lyrics
                HStack(spacing: 32) {
                    // Left Cover & Quality/Speed
                    VStack(spacing: 18) {
                        AsyncImage(url: player.currentTrack?.meta.pic_url.flatMap(URL.init)) { phase in
                            switch phase {
                            case .success(let img):
                                img.resizable().scaledToFill()
                            default:
                                ZStack {
                                    RoundedRectangle(cornerRadius: 18)
                                        .fill(.white.opacity(0.1))
                                    Image(systemName: "music.note")
                                        .font(.system(size: 56))
                                        .foregroundStyle(.white.opacity(0.5))
                                }
                            }
                        }
                        .frame(width: 260, height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                        .shadow(color: .black.opacity(0.4), radius: 24, y: 12)

                        HStack(spacing: 12) {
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
                                Label(player.resolvedQuality?.displayName ?? "音质", systemImage: "hifispeaker.fill")
                                    .font(.caption)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(.white.opacity(0.14))
                                    .clipShape(Capsule())
                            }
                            #if os(macOS)
                            .menuStyle(.borderlessButton)
                            #endif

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
                        }
                        .foregroundStyle(.white)

                        // Lyric Time Offset Control (-0.5s / reset / +0.5s)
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
                            .help("歌词延后 0.5 秒")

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
                            .help("点击重置歌词时间偏移")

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
                            .help("歌词提前 0.5 秒")
                        }
                        .foregroundStyle(.white)
                    }
                    .frame(maxWidth: 300)

                    // Right Synchronized Lyrics
                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            if let lines = player.lyricBundle?.lines, !lines.isEmpty {
                                LazyVStack(alignment: .leading, spacing: 18) {
                                    Spacer().frame(height: 80)
                                    ForEach(Array(lines.enumerated()), id: \.element.id) { idx, line in
                                        let isActive = idx == player.currentLyricIndex
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(line.text)
                                                .font(isActive ? .title2.bold() : .title3)
                                                .foregroundStyle(isActive ? .white : .white.opacity(0.45))

                                            if state.settings.show_translation, let trans = line.translation {
                                                Text(trans)
                                                    .font(.subheadline)
                                                    .foregroundStyle(isActive ? .white.opacity(0.88) : .white.opacity(0.32))
                                            }

                                            if state.settings.show_romaji, let roma = line.romaji {
                                                Text(roma)
                                                    .font(.caption)
                                                    .foregroundStyle(.white.opacity(isActive ? 0.72 : 0.25))
                                            }
                                        }
                                        .id(idx)
                                        .contentShape(Rectangle())
                                        .onTapGesture {
                                            let targetSecs = max(0.0, (Double(line.time_ms) - player.lyricOffsetMs) / 1000.0)
                                            player.seek(to: targetSecs)
                                        }
                                        .pointingHandCursor()
                                    }
                                    Spacer().frame(height: 160)
                                }
                                .padding(.horizontal)
                            } else {
                                VStack {
                                    Spacer().frame(height: 140)
                                    Text("暂无歌词")
                                        .font(.title3)
                                        .foregroundStyle(.white.opacity(0.5))
                                }
                            }
                        }
                        .onChange(of: player.currentLyricIndex) { _, newIdx in
                            guard newIdx >= 0 else { return }
                            withAnimation(.easeInOut(duration: 0.35)) {
                                proxy.scrollTo(newIdx, anchor: .center)
                            }
                        }
                    }
                }
                .padding(.horizontal, 28)
                .frame(maxHeight: .infinity)

                // Bottom Progress + Controls
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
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

                    HStack(spacing: 24) {
                        Button { player.playMode = player.playMode.next() } label: {
                            Image(systemName: player.playMode.iconName)
                                .font(.system(size: AppIconSize.nowPlayingControl))
                                .frame(width: AppIconSize.nowPlayingControlBox, height: AppIconSize.nowPlayingControlBox)
                        }
                        Button { Task { await player.playPrevious() } } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: AppIconSize.nowPlayingControl))
                                .frame(width: AppIconSize.nowPlayingControlBox, height: AppIconSize.nowPlayingControlBox)
                        }
                        Button { player.togglePlayPause() } label: {
                            Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: AppIconSize.nowPlayingPrimary))
                        }
                        Button { Task { await player.playNext() } } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: AppIconSize.nowPlayingControl))
                                .frame(width: AppIconSize.nowPlayingControlBox, height: AppIconSize.nowPlayingControlBox)
                        }
                        if let track = player.currentTrack {
                            Button { appState.toggleLove(track) } label: {
                                Image(systemName: appState.lovedTrackIds.contains(track.id) ? "heart.fill" : "heart")
                                    .font(.system(size: AppIconSize.nowPlayingControl))
                                    .frame(width: AppIconSize.nowPlayingControlBox, height: AppIconSize.nowPlayingControlBox)
                                    .foregroundStyle(appState.lovedTrackIds.contains(track.id) ? .pink : .white)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .pointingHandCursor()
                    .foregroundStyle(.white)
                }
                .padding(.horizontal, 36)
                .padding(.bottom, 26)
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
    }

    private func formatTime(_ secs: Double) -> String {
        guard secs.isFinite && secs >= 0 else { return "00:00" }
        let total = Int(secs)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
