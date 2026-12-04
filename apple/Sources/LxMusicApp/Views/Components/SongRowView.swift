import SwiftUI
#if os(macOS)
import AppKit
#endif

public struct SongRowView: View {
    @Environment(AppState.self) private var appState
    let track: MusicTrack
    let index: Int?
    let onPlay: () -> Void
    var onRemoveFromPlaylist: (() -> Void)? = nil
    var downloadedFilePath: String? = nil
    var customRemoveLabel: String? = nil

    private var isCurrent: Bool {
        appState.player.currentTrack?.id == track.id
    }

    private var isLoved: Bool {
        appState.lovedTrackIds.contains(track.id)
    }

    public var body: some View {
        let s = appState.strings
        #if os(iOS)
        let rowSpacing: CGFloat = 8
        #else
        let rowSpacing: CGFloat = 12
        #endif
        HStack(spacing: rowSpacing) {
            if let idx = index {
                Group {
                    if isCurrent && appState.player.isPlaying {
                        Image(systemName: "waveform")
                            .foregroundStyle(appState.theme.accent)
                            .symbolEffect(.variableColor.iterative)
                    } else {
                        Text("\(idx + 1)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                #if os(iOS)
                .frame(width: 22, alignment: .center)
                #else
                .frame(width: 28, alignment: .center)
                #endif
            }

            // Cover Thumbnail
            AsyncImage(url: track.meta.pic_url.flatMap(URL.init)) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    ZStack {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(appState.theme.accent.opacity(0.14))
                        Image(systemName: "music.note")
                            .font(.caption)
                            .foregroundStyle(appState.theme.accent)
                    }
                }
            }
            .frame(width: 40, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 6))

            // Title & Singer
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(track.name)
                        .font(.body.weight(isCurrent ? .semibold : .regular))
                        .foregroundStyle(isCurrent ? appState.theme.accent : .primary)
                        .lineLimit(1)

                    if let badge = track.highestQualityBadge {
                        Text(badge)
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(appState.theme.accent.opacity(0.16))
                            .foregroundStyle(appState.theme.accent)
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }

                    Text(track.source.shortTag)
                        .font(.system(size: 9, weight: .medium))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.secondary.opacity(0.15))
                        .foregroundStyle(.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                }

                HStack(spacing: 6) {
                    Text(track.singer.isEmpty ? s.unknownArtist : track.singer)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if !track.meta.album_name.isEmpty {
                        Text("·")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                        Text(track.meta.album_name)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 4)

            #if os(macOS)
            // Duration
            if let interval = track.interval {
                Text(interval)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 44, alignment: .trailing)
            }
            #endif

            // Quick Actions (unified icon sizing, no overlap on macOS Menu)
            HStack(spacing: 8) {
                #if os(macOS)
                Button {
                    if isCurrent {
                        appState.player.togglePlayPause()
                    } else {
                        onPlay()
                    }
                } label: {
                    Image(systemName: isCurrent && appState.player.isPlaying ? "pause.fill" : "play.fill")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 12, height: 12)
                        .foregroundStyle(isCurrent ? appState.theme.accent : .secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help(isCurrent && appState.player.isPlaying ? s.pause : s.play)
                #endif

                Button {
                    appState.toggleLove(track)
                } label: {
                    Image(systemName: isLoved ? "heart.fill" : "heart")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 13, height: 13)
                        .foregroundStyle(isLoved ? .pink : .secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
                .help(isLoved ? s.unfavorite : s.favorite)

                Menu {
                    Button {
                        onPlay()
                    } label: {
                        Label(s.playNow, systemImage: "play.fill")
                    }

                    Menu(s.addToPlaylist) {
                        ForEach(appState.playlists) { pl in
                            Button(pl.name) {
                                appState.addTrack(track, toPlaylist: pl.id)
                            }
                        }
                    }

                    Menu(s.downloadQuality) {
                        ForEach(Quality.allCases) { q in
                            Button(q.displayName) {
                                appState.startDownload(track, quality: q)
                            }
                        }
                    }

                    #if os(macOS)
                    if let filePath = downloadedFilePath, !filePath.isEmpty {
                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: filePath)])
                        } label: {
                            Label(s.revealInFinder, systemImage: "folder")
                        }
                    }
                    #endif

                    if let onRemove = onRemoveFromPlaylist {
                        Divider()
                        Button(role: .destructive, action: onRemove) {
                            Label(customRemoveLabel ?? s.removeFromPlaylist, systemImage: "trash")
                        }
                    }

                    Divider()
                    Button(role: .destructive) {
                        appState.addDislike(track: track)
                    } label: {
                        Label(s.dislikeTrack, systemImage: "hand.raised.slash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 14, height: 14)
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                #if os(macOS)
                .menuStyle(.borderlessButton)
                #endif
                .menuIndicator(.hidden)
                .fixedSize()
                .pointingHandCursor()
                .help(s.moreActions)
            }
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 10)
        .background(isCurrent ? appState.theme.accent.opacity(0.08) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if isCurrent {
                appState.player.togglePlayPause()
            } else {
                onPlay()
            }
        }
        #if os(iOS)
        .onTapGesture {
            if isCurrent {
                appState.player.togglePlayPause()
            } else {
                onPlay()
            }
        }
        #endif
    }
}
