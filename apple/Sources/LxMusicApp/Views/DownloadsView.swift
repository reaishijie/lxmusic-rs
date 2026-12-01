import SwiftUI
#if os(macOS)
import AppKit
#endif

public struct DownloadsView: View {
    @Environment(AppState.self) private var appState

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
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("下载管理")
                        .font(.title3.bold())
                    Text("支持自动写入 ID3/FLAC 标签、封面与内嵌歌词，已下载歌曲可离线播放")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if !completedTasks.isEmpty {
                    Button {
                        if let first = completedTasks.first {
                            playDownload(first)
                        }
                    } label: {
                        Label("播放全部 (\(completedTasks.count))", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appState.theme.accent)
                    .pointingHandCursor()
                }
                Button {
                    appState.reloadDownloads()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .pointingHandCursor()
            }
            .padding()

            Divider()

            if appState.downloads.isEmpty {
                Spacer()
                ContentUnavailableView(
                    "暂无下载任务",
                    systemImage: "arrow.down.circle",
                    description: Text("在任意歌曲右侧菜单中选择「下载音质」即可开始下载")
                )
                Spacer()
            } else {
                List {
                    ForEach(appState.downloads) { task in
                        let isCurrent = appState.player.currentTrack?.id == task.track.id
                        HStack(spacing: 12) {
                            if task.status == .Completed {
                                Button {
                                    playDownload(task)
                                } label: {
                                    Image(systemName: isCurrent && appState.player.isPlaying ? "waveform" : "play.circle.fill")
                                        .font(.system(size: 22))
                                        .foregroundStyle(appState.theme.accent)
                                        .frame(width: 28, height: 28)
                                }
                                .buttonStyle(.plain)
                                .help("播放已下载音频")
                                .pointingHandCursor()
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(task.track.name)
                                        .font(.body.weight(isCurrent ? .semibold : .medium))
                                        .foregroundStyle(isCurrent ? appState.theme.accent : .primary)
                                    Text(task.quality.badgeText)
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(appState.theme.accent.opacity(0.16))
                                        .foregroundStyle(appState.theme.accent)
                                        .clipShape(RoundedRectangle(cornerRadius: 4))
                                }
                                Text("\(task.track.singer) · \(task.status_text)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)

                                if task.status == .Downloading {
                                    ProgressView(value: task.progress)
                                        .tint(appState.theme.accent)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                            .onTapGesture {
                                if task.status == .Completed {
                                    playDownload(task)
                                }
                            }
                            .pointingHandCursor()

                            #if os(macOS)
                            if task.status == .Completed {
                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: task.file_path)])
                                } label: {
                                    Image(systemName: "folder")
                                        .font(.system(size: AppIconSize.rowAction))
                                        .frame(width: AppIconSize.rowActionBox, height: AppIconSize.rowActionBox)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(.secondary)
                                .help("在访达中显示")
                                .pointingHandCursor()
                            }
                            #endif

                            if task.status == .Failed {
                                Button("重试") {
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
                        }
                        .padding(.vertical, 6)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("下载管理")
        .onAppear {
            appState.reloadDownloads()
        }
    }
}
