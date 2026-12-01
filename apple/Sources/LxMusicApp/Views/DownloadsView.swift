import SwiftUI
#if os(macOS)
import AppKit
#endif

public struct DownloadsView: View {
    @Environment(AppState.self) private var appState

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("下载管理")
                        .font(.title3.bold())
                    Text("支持自动写入 ID3/FLAC 标签、封面与内嵌歌词")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    appState.reloadDownloads()
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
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
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(task.track.name)
                                        .font(.body.weight(.medium))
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

                            Spacer()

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
                            }
                            #endif

                            if task.status == .Failed {
                                Button("重试") {
                                    appState.startDownload(task.track, quality: task.quality)
                                }
                                .buttonStyle(.bordered)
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
