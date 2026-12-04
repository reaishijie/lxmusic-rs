import SwiftUI

public struct LeaderboardView: View {
    @Environment(AppState.self) private var appState

    public var body: some View {
        VStack(spacing: 0) {
            // Platform selector
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MusicSource.onlineSources) { src in
                        Button {
                            appState.loadLeaderboardBoards(for: src)
                            if let first = appState.leaderboardBoards.first {
                                Task { await appState.selectLeaderboard(first) }
                            }
                        } label: {
                            Text(appState.strings.sourceDisplayName(src))
                                .font(.subheadline.weight(appState.leaderboardSource == src ? .semibold : .regular))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(appState.leaderboardSource == src ? appState.theme.accent : Color.secondary.opacity(0.12))
                                .foregroundStyle(appState.leaderboardSource == src ? .white : .primary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .pointingHandCursor()
                    }
                }
            }
            #if os(iOS)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            #else
            .padding()
            #endif

            Divider()

            #if os(iOS)
            // Compact iOS layout: horizontal board selector + full-width track list
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(appState.leaderboardBoards) { board in
                        let selected = appState.selectedBoard?.id == board.id
                        Button {
                            Task { await appState.selectLeaderboard(board) }
                        } label: {
                            Text(board.name)
                                .font(.caption.weight(selected ? .semibold : .regular))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(selected ? appState.theme.accent.opacity(0.18) : Color.secondary.opacity(0.10))
                                .foregroundStyle(selected ? appState.theme.accent : .primary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }

            Divider()

            leaderboardTracksPane
            #else
            HStack(spacing: 0) {
                // Board List
                VStack(spacing: 0) {
                    HStack {
                        Text(appState.strings.leaderboardCategories)
                            .font(.headline)
                        Spacer()
                        Text("\(appState.leaderboardBoards.count)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 60)

                    Divider()

                    List(appState.leaderboardBoards) { board in
                        Button {
                            Task { await appState.selectLeaderboard(board) }
                        } label: {
                            HStack {
                                Text(board.name)
                                    .font(.subheadline.weight(appState.selectedBoard?.id == board.id ? .semibold : .regular))
                                    .foregroundStyle(appState.selectedBoard?.id == board.id ? appState.theme.accent : .primary)
                                Spacer()
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(appState.selectedBoard?.id == board.id ? appState.theme.accent.opacity(0.12) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .pointingHandCursor()
                        .listRowSeparator(.hidden)
                    }
                    .listStyle(.plain)
                }
                .frame(width: 175)

                Divider()

                leaderboardTracksPane
            }
            #endif
        }
        .navigationTitle(appState.strings.navLeaderboard)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var leaderboardTracksPane: some View {
        VStack(spacing: 0) {
            HStack {
                if let board = appState.selectedBoard {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(board.name)
                            .font(.headline)
                            .lineLimit(1)
                        Text(appState.strings.trackCountText(appState.leaderboardTracks.count))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button {
                    if let first = appState.leaderboardTracks.first {
                        Task {
                            await appState.player.play(track: first, inQueue: appState.leaderboardTracks)
                        }
                    }
                } label: {
                    Label(appState.strings.playAll, systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                #if os(iOS)
                .controlSize(.small)
                #endif
                .tint(appState.theme.accent)
                .disabled(appState.leaderboardTracks.isEmpty)
            }
            .padding(.horizontal, 14)
            .frame(height: 52)

            Divider()

            if appState.isLoadingLeaderboard {
                Spacer()
                ProgressView(appState.strings.loadingLeaderboard)
                Spacer()
            } else {
                List {
                    ForEach(Array(appState.leaderboardTracks.enumerated()), id: \.element.id) { idx, track in
                        SongRowView(track: track, index: idx) {
                            Task {
                                await appState.player.play(track: track, inQueue: appState.leaderboardTracks)
                            }
                        }
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6))
                    }
                }
                .listStyle(.plain)
            }
        }
    }
}
