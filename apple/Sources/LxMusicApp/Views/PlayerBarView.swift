import SwiftUI

public struct PlayerBarView: View {
    @Environment(AppState.self) private var appState

    public var body: some View {
        @Bindable var state = appState
        let player = appState.player

        VStack(spacing: 0) {
            if let err = player.errorBanner {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.yellow)
                    Text(err)
                        .font(.caption)
                        .lineLimit(2)
                    Spacer()
                    Button(appState.strings.close) { player.errorBanner = nil }
                        .font(.caption)
                        .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Color.red.opacity(0.14))
            }

            // Thin interactive progress bar along top edge
            GeometryReader { geo in
                let ratio = player.duration > 0 ? min(1, max(0, player.currentTime / player.duration)) : 0
                ZStack(alignment: .leading) {
                    Rectangle().fill(Color.secondary.opacity(0.18))
                    Rectangle()
                        .fill(appState.theme.accent)
                        .frame(width: geo.size.width * ratio)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let pct = min(1, max(0, value.location.x / max(1, geo.size.width)))
                            player.seek(to: pct * player.duration)
                        }
                )
            }
            .frame(height: 4)
            .pointingHandCursor()

            #if os(iOS)
            compactMobileBar(state: state, player: player)
            #else
            desktopPlayerBar(state: state, player: player)
            #endif
        }
        #if os(iOS)
        .sheet(isPresented: $state.showQueueSheet) {
            PlayQueuePopover()
                .environment(appState)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        #endif
    }

    #if os(iOS)
    private func compactMobileBar(state: AppState, player: AudioPlayer) -> some View {
        HStack(spacing: 10) {
            Button {
                state.showNowPlaying = true
            } label: {
                HStack(spacing: 10) {
                    AsyncImage(url: player.currentTrack?.meta.pic_url.flatMap(URL.init)) { phase in
                        switch phase {
                        case .success(let img):
                            img.resizable().scaledToFill()
                        default:
                            ZStack {
                                RoundedRectangle(cornerRadius: 7)
                                    .fill(appState.theme.accent.opacity(0.18))
                                Image(systemName: "music.note")
                                    .font(.caption)
                                    .foregroundStyle(appState.theme.accent)
                            }
                        }
                    }
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 7))

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(player.currentTrack?.name ?? appState.strings.selectTrackHint)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)
                            if let badge = player.sleepTimerBadgeText {
                                Text(badge)
                                    .font(.system(size: 9, weight: .bold).monospacedDigit())
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(appState.theme.accent.opacity(0.18))
                                    .foregroundStyle(appState.theme.accent)
                                    .clipShape(Capsule())
                            }
                        }

                        Text(player.currentLyricText.isEmpty
                             ? (player.currentTrack?.singer ?? appState.strings.selectTrackHint)
                             : player.currentLyricText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 6) {
                Button {
                    player.togglePlayPause()
                } label: {
                    Group {
                        if player.isLoading {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: 28))
                                .foregroundStyle(appState.theme.accent)
                        }
                    }
                    .frame(width: 34, height: 34)
                }
                .buttonStyle(.plain)

                Button {
                    Task { await player.playNext() }
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 15))
                        .frame(width: 28, height: 30)
                }
                .buttonStyle(.plain)

                Button {
                    state.showQueueSheet = true
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 16))
                        .frame(width: 28, height: 30)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }
    #endif

    #if os(macOS)
    private func desktopPlayerBar(state: AppState, player: AudioPlayer) -> some View {
        @Bindable var bindableState = state
        let s = appState.strings
        return HStack(spacing: 16) {
            // Track Info (Tap to open NowPlaying)
            Button {
                state.showNowPlaying = true
            } label: {
                HStack(spacing: 10) {
                    AsyncImage(url: player.currentTrack?.meta.pic_url.flatMap(URL.init)) { phase in
                        switch phase {
                        case .success(let img):
                            img.resizable().scaledToFill()
                        default:
                            ZStack {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(appState.theme.accent.opacity(0.18))
                                Image(systemName: "music.note")
                                    .foregroundStyle(appState.theme.accent)
                            }
                        }
                    }
                    .frame(width: 46, height: 46)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(player.currentTrack?.name ?? s.notPlaying)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1)

                            if let q = player.resolvedQuality {
                                Text(q.badgeText)
                                    .font(.system(size: 9, weight: .bold))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(appState.theme.accent.opacity(0.18))
                                    .foregroundStyle(appState.theme.accent)
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                            }
                        }

                        Text(player.currentLyricText.isEmpty
                             ? (player.currentTrack?.singer ?? s.selectTrackHint)
                             : player.currentLyricText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .frame(minWidth: 180, maxWidth: 280, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .pointingHandCursor()
            .help(s.openNowPlaying)

            Spacer()

            // Transport Controls (unified icon sizing)
            HStack(spacing: 14) {
                Button {
                    player.playMode = player.playMode.next()
                } label: {
                    Image(systemName: player.playMode.iconName)
                        .font(.system(size: AppIconSize.playerControl))
                        .foregroundStyle(.secondary)
                        .frame(width: AppIconSize.playerControlBox, height: AppIconSize.playerControlBox)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help(s.playModeName(player.playMode))

                Button {
                    Task { await player.playPrevious() }
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: AppIconSize.playerControl))
                        .frame(width: AppIconSize.playerControlBox, height: AppIconSize.playerControlBox)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help("\(s.previousTrack) (⌘←)")

                Button {
                    player.togglePlayPause()
                } label: {
                    Group {
                        if player.isLoading {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                .font(.system(size: AppIconSize.playerPrimary))
                                .foregroundStyle(appState.theme.accent)
                        }
                    }
                    .frame(width: 38, height: 38)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help("\(player.isPlaying ? s.pause : s.play) (⌘Space)")

                Button {
                    Task { await player.playNext() }
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: AppIconSize.playerControl))
                        .frame(width: AppIconSize.playerControlBox, height: AppIconSize.playerControlBox)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help("\(s.nextTrack) (⌘→)")

                if let track = player.currentTrack {
                    let loved = appState.lovedTrackIds.contains(track.id)
                    Button {
                        appState.toggleLove(track)
                    } label: {
                        Image(systemName: loved ? "heart.fill" : "heart")
                            .font(.system(size: AppIconSize.playerControl))
                            .foregroundStyle(loved ? .pink : .secondary)
                            .frame(width: AppIconSize.playerControlBox, height: AppIconSize.playerControlBox)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .pointingHandCursor()
                    .help(loved ? s.unfavorite : s.favorite)
                }
            }

            Spacer()

            // Time + Volume + Sleep Timer + Desktop Lyric + Queue
            HStack(spacing: 10) {
                Text("\(formatTime(player.currentTime)) / \(formatTime(player.duration))")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)

                HStack(spacing: 6) {
                    Image(systemName: player.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.system(size: AppIconSize.rowAction))
                        .foregroundStyle(.secondary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                    StyledSlider(
                        value: Binding(
                            get: { Double(player.volume) },
                            set: { player.volume = Float($0) }
                        ),
                        in: 0...1,
                        tint: appState.theme.accent
                    )
                    .frame(width: 82)
                }
                .contentShape(Rectangle())
                .help("\(s.volume) \(Int((player.volume * 100).rounded()))%")

                // Sleep timer button
                Button {
                    state.showSleepTimerSheet = true
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: player.isSleepTimerActive ? "moon.zzz.fill" : "moon.zzz")
                            .font(.system(size: 13))
                        if let badge = player.sleepTimerBadgeText {
                            Text(badge)
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        }
                    }
                    .padding(.horizontal, player.isSleepTimerActive ? 6 : 0)
                    .frame(minWidth: AppIconSize.playerControlBox, minHeight: 22)
                    .background(player.isSleepTimerActive ? appState.theme.accent.opacity(0.18) : Color.clear)
                    .foregroundStyle(player.isSleepTimerActive ? appState.theme.accent : .secondary)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help(appState.strings.sleepTimer)

                Button {
                    DesktopLyricPanelController.shared.toggle(appState: appState)
                } label: {
                    Text(s.lyricBadgeShort)
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, s.lyricBadgeShort.count > 1 ? 5 : 0)
                        .frame(minWidth: AppIconSize.playerControlBox, minHeight: 22)
                        .background(appState.isDesktopLyricOpen ? appState.theme.accent : Color.secondary.opacity(0.16))
                        .foregroundStyle(appState.isDesktopLyricOpen ? .white : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help(appState.isDesktopLyricOpen ? s.closeDesktopLyric : s.openDesktopLyric)

                Button {
                    state.showQueueSheet.toggle()
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: AppIconSize.playerControl))
                        .frame(width: AppIconSize.playerControlBox, height: AppIconSize.playerControlBox)
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help("\(s.playQueue) (\(player.queue.count))")
                .popover(isPresented: $bindableState.showQueueSheet) {
                    PlayQueuePopover()
                        .environment(appState)
                        .frame(width: 340, height: 420)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }
    #endif

    private func formatTime(_ secs: Double) -> String {
        guard secs.isFinite && secs >= 0 else { return "00:00" }
        let total = Int(secs)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}

private struct PlayQueuePopover: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("\(appState.strings.playQueue) (\(appState.player.queue.count))")
                    .font(.headline)
                Spacer()
                Button(appState.strings.clear) {
                    appState.player.queue.removeAll()
                    appState.player.saveSessionState()
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                #if os(iOS)
                Button(appState.strings.close) {
                    dismiss()
                }
                .font(.caption)
                .padding(.leading, 8)
                #endif
            }
            .padding()
            Divider()
            List {
                ForEach(Array(appState.player.queue.enumerated()), id: \.element.id) { _, track in
                    HStack {
                        Text(track.name)
                            .font(.subheadline.weight(appState.player.currentTrack?.id == track.id ? .semibold : .regular))
                            .foregroundStyle(appState.player.currentTrack?.id == track.id ? appState.theme.accent : .primary)
                            .lineLimit(1)
                        Spacer()
                        Text(track.singer)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        Task { await appState.player.play(track: track) }
                    }
                }
            }
            .listStyle(.plain)
        }
    }
}
