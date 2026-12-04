import SwiftUI
import UniformTypeIdentifiers

public struct MyPlaylistsView: View {
    @Environment(AppState.self) private var appState
    @State private var showNewPlaylistAlert = false
    @State private var newPlaylistName = ""
    @State private var showOnlineImportSheet = false
    @State private var importSourceHint = "auto"
    @State private var importLinkOrId = ""
    @State private var isImportingOnline = false
    @State private var showLocalFolderImporter = false
    @State private var showHistoryMode = false
    @State private var draggingPlaylistId: String?
    @State private var draggingTrackId: String?

    public var body: some View {
        let s = appState.strings
        Group {
            #if os(iOS)
            VStack(spacing: 0) {
                // Horizontal playlist selector strip + actions
                HStack(spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(appState.playlists) { pl in
                                let selected = !showHistoryMode && appState.selectedPlaylistId == pl.id
                                Button {
                                    showHistoryMode = false
                                    appState.loadPlaylistTracks(pl.id)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: pl.id == "love" ? "heart.fill" : (pl.is_system ? "music.note.list" : "list.bullet"))
                                            .font(.caption2)
                                            .foregroundStyle(selected ? .white : (pl.id == "love" ? .pink : appState.theme.accent))
                                        Text(pl.name)
                                            .font(.caption.weight(selected ? .semibold : .regular))
                                            .lineLimit(1)
                                        Text("\(pl.track_count)")
                                            .font(.caption2)
                                            .opacity(0.75)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(selected ? appState.theme.accent : Color.secondary.opacity(0.12))
                                    .foregroundStyle(selected ? .white : .primary)
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    if !pl.is_system {
                                        Button(role: .destructive) {
                                            appState.deletePlaylist(id: pl.id)
                                        } label: {
                                            Label(s.deletePlaylist, systemImage: "trash")
                                        }
                                    }
                                }
                            }

                            Button {
                                showHistoryMode = true
                                appState.reloadPlayHistory()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "clock.arrow.circlepath")
                                        .font(.caption2)
                                    Text(s.recentPlays)
                                        .font(.caption.weight(showHistoryMode ? .semibold : .regular))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(showHistoryMode ? appState.theme.accent : Color.secondary.opacity(0.12))
                                .foregroundStyle(showHistoryMode ? .white : .primary)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button {
                        showOnlineImportSheet = true
                    } label: {
                        Image(systemName: "link.badge.plus")
                            .font(.system(size: 16))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)

                    Button {
                        showNewPlaylistAlert = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .medium))
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)

                Divider()

                playlistTracksPane(s: s)
            }
            #else
            HStack(spacing: 0) {
                // Left Playlist Sidebar
                VStack(spacing: 0) {
                    HStack(spacing: 4) {
                        Text(s.navMyPlaylists)
                            .font(.headline)
                        Spacer()
                        Button {
                            showOnlineImportSheet = true
                        } label: {
                            Image(systemName: "link.badge.plus")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 14, height: 14)
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain)
                        .pointingHandCursor()
                        .help(s.importOnlinePlaylist)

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
                        .help(s.newPlaylist)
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
                                                Label(s.deletePlaylist, systemImage: "trash")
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
                                Text(s.recentPlays)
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

                playlistTracksPane(s: s)
            }
            #endif
        }
        .navigationTitle(s.navMyPlaylists)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .alert(s.newPlaylist, isPresented: $showNewPlaylistAlert) {
            TextField(s.playlistName, text: $newPlaylistName)
            Button(s.cancel, role: .cancel) { newPlaylistName = "" }
            Button(s.create) {
                appState.createPlaylist(name: newPlaylistName)
                newPlaylistName = ""
            }
        }
        .sheet(isPresented: $showOnlineImportSheet) {
            VStack(alignment: .leading, spacing: 14) {
                Text(s.importOnlinePlaylist)
                    .font(.title3.bold())
                Text(s.importOnlineDesc)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                HStack(spacing: 8) {
                    Text(s.sourcePlatform)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Picker("", selection: $importSourceHint) {
                        Text(s.sourceAuto).tag("auto")
                        Text(s.sourceWy).tag("wy")
                        Text(s.sourceTx).tag("tx")
                        Text(s.sourceKw).tag("kw")
                        Text(s.sourceKg).tag("kg")
                        Text(s.sourceMg).tag("mg")
                    }
                    .labelsHidden()
                    .frame(width: 140)
                }

                TextField(
                    "",
                    text: $importLinkOrId,
                    prompt: Text(s.importOnlinePlaceholder)
                )
                .labelsHidden()
                .textFieldStyle(.roundedBorder)

                HStack {
                    Spacer()
                    Button(s.cancel) {
                        showOnlineImportSheet = false
                    }
                    .disabled(isImportingOnline)
                    .pointingHandCursor()

                    Button {
                        isImportingOnline = true
                        Task {
                            let ok = await appState.importOnlinePlaylist(
                                sourceHint: importSourceHint,
                                linkOrId: importLinkOrId
                            )
                            isImportingOnline = false
                            if ok {
                                showHistoryMode = false
                                importLinkOrId = ""
                                showOnlineImportSheet = false
                            }
                        }
                    } label: {
                        if isImportingOnline {
                            ProgressView()
                                .controlSize(.small)
                                .padding(.horizontal, 10)
                        } else {
                            Text(s.startImport)
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appState.theme.accent)
                    .disabled(isImportingOnline || importLinkOrId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .pointingHandCursor()
                }
            }
            .padding(20)
            #if os(macOS)
            .frame(width: 460)
            #else
            .presentationDetents([.medium])
            #endif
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
    private func playlistTracksPane(s: AppStrings) -> some View {
        VStack(spacing: 0) {
            let displayedTracks = showHistoryMode ? appState.playHistory : appState.currentPlaylistTracks
            let title = showHistoryMode
                ? s.recentPlays
                : (appState.playlists.first(where: { $0.id == appState.selectedPlaylistId })?.name ?? s.navMyPlaylists)

            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .lineLimit(1)
                    Text(s.trackCountText(displayedTracks.count))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)

                if !showHistoryMode {
                    Button {
                        showLocalFolderImporter = true
                    } label: {
                        #if os(iOS)
                        Image(systemName: "folder.badge.plus")
                        #else
                        Label(s.importLocalFolder, systemImage: "folder.badge.plus")
                        #endif
                    }
                    .buttonStyle(.bordered)
                    #if os(iOS)
                    .controlSize(.small)
                    #endif
                }

                Button {
                    if let first = displayedTracks.first {
                        Task { await appState.player.play(track: first, inQueue: displayedTracks) }
                    }
                } label: {
                    Label(s.playAll, systemImage: "play.fill")
                }
                .buttonStyle(.borderedProminent)
                #if os(iOS)
                .controlSize(.small)
                #endif
                .tint(appState.theme.accent)
                .disabled(displayedTracks.isEmpty)
            }
            .padding(.horizontal, 14)
            .frame(height: 54)

            Divider()

            if displayedTracks.isEmpty {
                Spacer()
                ContentUnavailableView(
                    showHistoryMode ? s.noPlayHistory : s.emptyPlaylist,
                    systemImage: "music.note",
                    description: Text(s.emptyPlaylistHint)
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
                            #if os(macOS)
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
                            #endif
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                }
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
        .help(isDraggable ? appState.strings.dragToReorderPlaylist : "")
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
