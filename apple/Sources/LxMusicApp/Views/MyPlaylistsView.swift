import SwiftUI
import UniformTypeIdentifiers

public struct MyPlaylistsView: View {
    @Environment(AppState.self) private var appState
    @State private var showNewPlaylistAlert = false
    @State private var newPlaylistName = ""
    @State private var showLocalFolderImporter = false
    @State private var showHistoryMode = false
    @State private var draggingPlaylistId: String?
    @State private var draggingTrackId: String?

    public var body: some View {
        HStack(spacing: 0) {
            // Left Playlist Sidebar
            VStack(spacing: 0) {
                HStack {
                    Text("我的歌单")
                        .font(.headline)
                    Spacer()
                    Button {
                        showNewPlaylistAlert = true
                    } label: {
                        Image(systemName: "plus")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 13, height: 13)
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .pointingHandCursor()
                    .help("新建歌单")
                }
                .padding(.horizontal, 16)
                .frame(height: 64)

                Divider()

                ScrollView {
                    VStack(spacing: 3) {
                        // System playlists (fixed at top)
                        ForEach(appState.playlists.filter(\.is_system)) { pl in
                            playlistRowView(pl, isDraggable: false)
                        }

                        // Custom user playlists (drag-to-reorder via onDrag/onDrop)
                        let customLists = appState.playlists.filter { !$0.is_system }
                        if !customLists.isEmpty {
                            Divider().padding(.vertical, 4)
                            ForEach(customLists) { pl in
                                playlistRowView(pl, isDraggable: true)
                                    .opacity(draggingPlaylistId == pl.id ? 0.45 : 1.0)
                                    .onDrag {
                                        draggingPlaylistId = pl.id
                                        return NSItemProvider(object: pl.id as NSString)
                                    }
                                    .onDrop(
                                        of: [.text],
                                        delegate: PlaylistDropDelegate(
                                            targetId: pl.id,
                                            draggingId: $draggingPlaylistId,
                                            appState: appState
                                        )
                                    )
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            appState.deletePlaylist(id: pl.id)
                                        } label: {
                                            Label("删除歌单", systemImage: "trash")
                                        }
                                    }
                            }
                        }

                        Divider().padding(.vertical, 4)

                        // Play history entry
                        HStack(spacing: 8) {
                            Image(systemName: "clock.arrow.circlepath")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 14, height: 14)
                                .frame(width: AppIconSize.sidebarBox, height: AppIconSize.sidebarBox)
                                .foregroundStyle(.secondary)
                            Text("最近播放")
                            Spacer()
                            Text("\(appState.playHistory.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(showHistoryMode ? appState.theme.accent.opacity(0.14) : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            showHistoryMode = true
                            appState.reloadPlayHistory()
                        }
                        .pointingHandCursor()
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
                }
            }
            .frame(width: 210)

            Divider()

            // Right Track Table
            VStack(spacing: 0) {
                let displayedTracks = showHistoryMode ? appState.playHistory : appState.currentPlaylistTracks
                let title = showHistoryMode
                    ? "最近播放"
                    : (appState.playlists.first(where: { $0.id == appState.selectedPlaylistId })?.name ?? "歌单")

                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.title3.bold())
                        Text("共 \(displayedTracks.count) 首歌曲")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()

                    if !showHistoryMode {
                        Button {
                            showLocalFolderImporter = true
                        } label: {
                            Label("导入本地目录", systemImage: "folder.badge.plus")
                        }
                        .buttonStyle(.bordered)
                    }

                    Button {
                        if let first = displayedTracks.first {
                            Task { await appState.player.play(track: first, inQueue: displayedTracks) }
                        }
                    } label: {
                        Label("播放全部", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appState.theme.accent)
                    .disabled(displayedTracks.isEmpty)
                }
                .padding(.horizontal, 16)
                .frame(height: 64)

                Divider()

                if displayedTracks.isEmpty {
                    Spacer()
                    ContentUnavailableView(
                        showHistoryMode ? "暂无播放记录" : "歌单为空",
                        systemImage: "music.note",
                        description: Text("可以从搜索、榜单添加歌曲，或导入本地音乐文件夹")
                    )
                    Spacer()
                } else {
                    ScrollView {
                        LazyVStack(spacing: 2) {
                            ForEach(Array(displayedTracks.enumerated()), id: \.element.id) { idx, track in
                                SongRowView(
                                    track: track,
                                    index: idx,
                                    onPlay: {
                                        Task { await appState.player.play(track: track, inQueue: displayedTracks) }
                                    },
                                    onRemoveFromPlaylist: showHistoryMode ? nil : {
                                        appState.removeTrack(track.id, fromPlaylist: appState.selectedPlaylistId)
                                    }
                                )
                                .opacity(draggingTrackId == track.id ? 0.45 : 1.0)
                                .onDrag {
                                    guard !showHistoryMode else { return NSItemProvider() }
                                    draggingTrackId = track.id
                                    return NSItemProvider(object: track.id as NSString)
                                }
                                .onDrop(
                                    of: [.text],
                                    delegate: TrackDropDelegate(
                                        targetId: track.id,
                                        enabled: !showHistoryMode,
                                        draggingId: $draggingTrackId,
                                        appState: appState
                                    )
                                )
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                    }
                }
            }
        }
        .navigationTitle("我的歌单")
        .alert("新建歌单", isPresented: $showNewPlaylistAlert) {
            TextField("歌单名称", text: $newPlaylistName)
            Button("取消", role: .cancel) { newPlaylistName = "" }
            Button("创建") {
                appState.createPlaylist(name: newPlaylistName)
                newPlaylistName = ""
            }
        }
        .fileImporter(
            isPresented: $showLocalFolderImporter,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let accessed = url.startAccessingSecurityScopedResource()
                appState.importLocalFolder(url.path)
                if accessed { url.stopAccessingSecurityScopedResource() }
            }
        }
    }

    @ViewBuilder
    private func playlistRowView(_ pl: Playlist, isDraggable: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: pl.id == "love" ? "heart" : (pl.is_system ? "music.note.list" : "list.bullet"))
                .resizable()
                .scaledToFit()
                .frame(width: 14, height: 14)
                .frame(width: AppIconSize.sidebarBox, height: AppIconSize.sidebarBox)
                .foregroundStyle(pl.id == "love" ? .pink : appState.theme.accent)
            Text(pl.name)
                .lineLimit(1)
            Spacer()
            Text("\(pl.track_count)")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(!showHistoryMode && appState.selectedPlaylistId == pl.id ? appState.theme.accent.opacity(0.14) : Color.clear)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .onTapGesture {
            showHistoryMode = false
            appState.loadPlaylistTracks(pl.id)
        }
        .pointingHandCursor()
        .help(isDraggable ? "按住拖动可调整歌单顺序" : "")
    }
}

private struct PlaylistDropDelegate: DropDelegate {
    let targetId: String
    @Binding var draggingId: String?
    let appState: AppState

    func dropEntered(info: DropInfo) {
        guard let fromId = draggingId, fromId != targetId else { return }
        let custom = appState.playlists.filter { !$0.is_system }
        guard let fromIdx = custom.firstIndex(where: { $0.id == fromId }),
              let toIdx = custom.firstIndex(where: { $0.id == targetId })
        else { return }
        withAnimation(.easeInOut(duration: 0.16)) {
            appState.moveCustomPlaylists(
                fromOffsets: IndexSet(integer: fromIdx),
                toOffset: toIdx > fromIdx ? toIdx + 1 : toIdx
            )
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingId = nil
        return true
    }
}

private struct TrackDropDelegate: DropDelegate {
    let targetId: String
    let enabled: Bool
    @Binding var draggingId: String?
    let appState: AppState

    func dropEntered(info: DropInfo) {
        guard enabled, let fromId = draggingId, fromId != targetId else { return }
        let tracks = appState.currentPlaylistTracks
        guard let fromIdx = tracks.firstIndex(where: { $0.id == fromId }),
              let toIdx = tracks.firstIndex(where: { $0.id == targetId })
        else { return }
        withAnimation(.easeInOut(duration: 0.16)) {
            appState.movePlaylistTracks(
                fromOffsets: IndexSet(integer: fromIdx),
                toOffset: toIdx > fromIdx ? toIdx + 1 : toIdx
            )
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingId = nil
        return true
    }
}
