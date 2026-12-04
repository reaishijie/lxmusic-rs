import SwiftUI

public struct SongListSquareView: View {
    @Environment(AppState.self) private var appState

    public var body: some View {
        @Bindable var state = appState

        VStack(spacing: 0) {
            // Controls
            VStack(spacing: 10) {
                #if os(iOS)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(MusicSource.onlineSources) { src in
                            Button {
                                appState.loadSongListTags(for: src)
                                Task { await appState.loadSongListPage(page: 1) }
                            } label: {
                                Text(appState.strings.sourceDisplayName(src))
                                    .font(.subheadline.weight(appState.songListSource == src ? .semibold : .regular))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(appState.songListSource == src ? appState.theme.accent : Color.secondary.opacity(0.12))
                                    .foregroundStyle(appState.songListSource == src ? .white : .primary)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                HStack(spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(appState.songListTags) { tag in
                                Button {
                                    state.selectedTagId = tag.id
                                    Task { await appState.loadSongListPage(page: 1) }
                                } label: {
                                    Text(tag.name)
                                        .font(.caption.weight(state.selectedTagId == tag.id ? .semibold : .regular))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(state.selectedTagId == tag.id ? appState.theme.accent.opacity(0.2) : Color.secondary.opacity(0.1))
                                        .foregroundStyle(state.selectedTagId == tag.id ? appState.theme.accent : .primary)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Picker(appState.strings.sortLabel, selection: $state.songListSort) {
                        Text(appState.strings.sortHot).tag("hot")
                        Text(appState.strings.sortNew).tag("new")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 96)
                    .onChange(of: state.songListSort) { _, _ in
                        Task { await appState.loadSongListPage(page: 1) }
                    }
                }
                #else
                HStack(spacing: 8) {
                    ForEach(MusicSource.onlineSources) { src in
                        Button {
                            appState.loadSongListTags(for: src)
                            Task { await appState.loadSongListPage(page: 1) }
                        } label: {
                            Text(appState.strings.sourceDisplayName(src))
                                .font(.subheadline.weight(appState.songListSource == src ? .semibold : .regular))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(appState.songListSource == src ? appState.theme.accent : Color.secondary.opacity(0.12))
                                .foregroundStyle(appState.songListSource == src ? .white : .primary)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    Picker(appState.strings.sortLabel, selection: $state.songListSort) {
                        Text(appState.strings.sortHot).tag("hot")
                        Text(appState.strings.sortNew).tag("new")
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 120)
                    .onChange(of: state.songListSort) { _, _ in
                        Task { await appState.loadSongListPage(page: 1) }
                    }
                }

                // Tag Bar
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(appState.songListTags) { tag in
                            Button {
                                state.selectedTagId = tag.id
                                Task { await appState.loadSongListPage(page: 1) }
                            } label: {
                                Text(tag.name)
                                    .font(.caption.weight(state.selectedTagId == tag.id ? .semibold : .regular))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(state.selectedTagId == tag.id ? appState.theme.accent.opacity(0.2) : Color.secondary.opacity(0.1))
                                    .foregroundStyle(state.selectedTagId == tag.id ? appState.theme.accent : .primary)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                #endif
            }
            #if os(iOS)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            #else
            .padding()
            #endif

            Divider()

            if appState.isLoadingSongLists {
                Spacer()
                ProgressView(appState.strings.loadingPlaylists)
                Spacer()
            } else {
                ScrollView {
                    #if os(iOS)
                    let gridColumns = [GridItem(.adaptive(minimum: 148, maximum: 190), spacing: 12)]
                    #else
                    let gridColumns = [GridItem(.adaptive(minimum: 155, maximum: 200), spacing: 16)]
                    #endif
                    LazyVGrid(columns: gridColumns, spacing: 14) {
                        ForEach(appState.songLists) { item in
                            Button {
                                Task { await appState.openSongListDetail(item) }
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    ZStack(alignment: .bottomTrailing) {
                                        AsyncImage(url: item.cover_url.flatMap(URL.init)) { phase in
                                            switch phase {
                                            case .success(let img):
                                                img.resizable().scaledToFill()
                                            default:
                                                RoundedRectangle(cornerRadius: 10)
                                                    .fill(appState.theme.accent.opacity(0.15))
                                                    .overlay(Image(systemName: "music.note.list").font(.title2).foregroundStyle(appState.theme.accent))
                                            }
                                        }
                                        .frame(height: 155)
                                        .frame(maxWidth: .infinity)
                                        .clipShape(RoundedRectangle(cornerRadius: 10))

                                        if let cnt = item.play_count {
                                            Text("▶ \(cnt)")
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(.black.opacity(0.6))
                                                .foregroundStyle(.white)
                                                .clipShape(Capsule())
                                                .padding(6)
                                        }
                                    }

                                    Text(item.name)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)

                                    if !item.author.isEmpty {
                                        Text(item.author)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .pointingHandCursor()
                        }
                    }
                    .padding()
                }
            }
        }
        .navigationTitle(appState.strings.navSongList)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .sheet(item: Binding(
            get: { appState.activeSongListDetail.map { SongListDetailWrapper(detail: $0) } },
            set: { if $0 == nil { appState.activeSongListDetail = nil } }
        )) { wrapper in
            SongListDetailSheet(detail: wrapper.detail)
                .environment(appState)
                #if os(macOS)
                .frame(minWidth: 680, minHeight: 520)
                #endif
        }
    }
}

private struct SongListDetailWrapper: Identifiable {
    var id: String { detail.info.id }
    let detail: SongListDetail
}

private struct SongListDetailSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss
    let detail: SongListDetail

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                AsyncImage(url: detail.info.cover_url.flatMap(URL.init)) { phase in
                    if case .success(let img) = phase {
                        img.resizable().scaledToFill()
                    } else {
                        Color.secondary.opacity(0.2)
                    }
                }
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 6) {
                    Text(detail.info.name)
                        .font(.title3.bold())
                        .lineLimit(2)
                    if !detail.info.author.isEmpty {
                        Text("\(appState.strings.playlistCreator)：\(detail.info.author)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 10) {
                        Button {
                            if let first = detail.tracks.first {
                                Task { await appState.player.play(track: first, inQueue: detail.tracks) }
                            }
                        } label: {
                            Label("\(appState.strings.playAll) (\(detail.tracks.count))", systemImage: "play.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(appState.theme.accent)

                        Button(appState.strings.close) { dismiss() }
                            .buttonStyle(.bordered)
                    }
                }
                Spacer()
            }
            .padding()

            Divider()

            List {
                ForEach(Array(detail.tracks.enumerated()), id: \.element.id) { idx, track in
                    SongRowView(track: track, index: idx) {
                        Task { await appState.player.play(track: track, inQueue: detail.tracks) }
                    }
                    .listRowSeparator(.hidden)
                }
            }
            .listStyle(.plain)
        }
    }
}
