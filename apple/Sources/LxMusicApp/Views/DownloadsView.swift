import SwiftUI
#if os(macOS)
import AppKit
#endif

public struct DownloadsView: View {
    @Environment(AppState.self) private var appState

    private var activeTasks: [DownloadTask] {
        appState.downloads.filter { $0.status != .Completed }
    }

    private var completedTasks: [DownloadTask] {
        appState.downloads.filter { $0.status == .Completed }
    }

    private func playDownload(_ task: DownloadTask) {
        let queue = completedTasks.map { $0.track }
        Task {
            await appState.player.play(track: task.track, inQueue: queue)
        }
    }

    public var body: some View {
        let s = appState.strings
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.navDownloads)
                        .font(.headline)
                        .lineLimit(1)
                    Text("\(s.downloaded) \(completedTasks.count) · \(s.downloadsSubtitle)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if !completedTasks.isEmpty {
                    Button {
                        if let first = completedTasks.first {
                            playDownload(first)
                        }
                    } label: {
                        Label(s.playAll, systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    #if os(iOS)
                    .controlSize(.small)
                    #endif
                    .tint(appState.theme.accent)
                    .pointingHandCursor()
                }
                Button {
                    appState.reloadDownloads()
                } label: {
                    #if os(iOS)
                    Image(systemName: "arrow.clockwise")
                    #else
                    Label(s.refresh, systemImage: "arrow.clockwise")
                    #endif
                }
                .buttonStyle(.bordered)
                #if os(iOS)
                .controlSize(.small)
                #endif
                .pointingHandCursor()
            }
            #if os(iOS)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            #else
            .padding()
            #endif

            Divider()

            if appState.downloads.isEmpty {
                Spacer()
                ContentUnavailableView(
                    s.noDownloads,
                    systemImage: "arrow.down.circle",
                    description: Text(s.noDownloadsHint)
                )
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        if !activeTasks.isEmpty {
                            HStack {
                                Text("\(s.inProgress) (\(activeTasks.count))")
                                    .font(.caption.bold())
                                    .foregroundStyle(.secondary)
                                Spacer()
                            }
                            .padding(.horizontal, 14)
                            .padding(.top, 10)
                            .padding(.bottom, 4)

                            ForEach(activeTasks) { task in
                                HStack(spacing: 12) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack(spacing: 6) {
                                            Text(task.track.name)
                                                .font(.body.weight(.medium))
                                                .lineLimit(1)
                                            Text(task.quality.badgeText)
                                                .font(.system(size: 9, weight: .bold))
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(appState.theme.accent.opacity(0.16))
                                                .foregroundStyle(appState.theme.accent)
                                                .clipShape(RoundedRectangle(cornerRadius: 3))
                                        }
                                        Text("\(task.track.singer) · \(task.status_text)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        if task.status == .Downloading {
                                            ProgressView(value: task.progress)
                                                .tint(appState.theme.accent)
                                        }
                                    }

                                    Spacer()

                                    if task.status == .Failed {
                                        Button(s.retry) {
                                            appState.startDownload(task.track, quality: task.quality)
                                        }
                                        .buttonStyle(.bordered)
                                        .pointingHandCursor()
                                    }

                                    Button(role: .destructive) {
                                        appState.deleteDownload(task.id)
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: AppIconSize.rowAction))
                                            .frame(width: AppIconSize.rowActionBox, height: AppIconSize.rowActionBox)
                                    }
                                    .buttonStyle(.plain)
                                    .foregroundStyle(.secondary)
                                    .pointingHandCursor()
                                    .help(s.deleteDownloadRecord)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.secondary.opacity(0.06))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .padding(.horizontal, 8)
                            }
                        }

                        if !completedTasks.isEmpty {
                            if !activeTasks.isEmpty {
                                HStack {
                                    Text("\(s.downloaded) (\(completedTasks.count))")
                                        .font(.caption.bold())
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                }
                                .padding(.horizontal, 14)
                                .padding(.top, 12)
                                .padding(.bottom, 4)
                            }

                            ForEach(Array(completedTasks.enumerated()), id: \.element.id) { idx, task in
                                SongRowView(
                                    track: task.track,
                                    index: idx,
                                    onPlay: { playDownload(task) },
                                    onRemoveFromPlaylist: { appState.deleteDownload(task.id) },
                                    downloadedFilePath: task.file_path,
                                    customRemoveLabel: s.deleteDownloadRecord
                                )
                            }
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .navigationTitle(s.navDownloads)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear {
            appState.reloadDownloads()
        }
    }
}
