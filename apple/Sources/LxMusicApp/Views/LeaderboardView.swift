import SwiftUI

public struct LeaderboardView: View {
    @Environment(AppState.self) private var appState

    public var body: some View {
        VStack(spacing: 0) {
            // Platform selector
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
                Spacer()
            }
            .padding()

            Divider()

            HStack(spacing: 0) {
                // Board List
                VStack(spacing: 0) {
                    HStack {
                        Text("榜单分类")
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

                // Track List
                VStack(spacing: 0) {
                    HStack {
                        if let board = appState.selectedBoard {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(board.name)
                                    .font(.title3.bold())
                                Text("共 \(appState.leaderboardTracks.count) 首歌曲")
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
                            Label("播放全部", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(appState.theme.accent)
                        .disabled(appState.leaderboardTracks.isEmpty)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 60)

                    Divider()

                    if appState.isLoadingLeaderboard {
                        Spacer()
                        ProgressView("正在加载榜单...")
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
                                .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
                            }
                        }
                        .listStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle("排行榜")
    }
}
