import SwiftUI

public struct SearchView: View {
    @Environment(AppState.self) private var appState

    private let sourceOptions: [(String, String)] = [
        ("all", "聚合"),
        ("wy", "网易"),
        ("tx", "QQ"),
        ("kw", "酷我"),
        ("kg", "酷狗"),
        ("mg", "咪咕"),
    ]

    public var body: some View {
        @Bindable var state = appState
        let s = appState.strings
        let sourceOptions: [(String, String)] = [
            ("all", s.sourceAll),
            ("wy", s.sourceWy),
            ("tx", s.sourceTx),
            ("kw", s.sourceKw),
            ("kg", s.sourceKg),
            ("mg", s.sourceMg),
        ]

        VStack(spacing: 0) {
            // Search Header
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                        TextField("", text: $state.searchKeyword, prompt: Text(s.searchPlaceholder))
                            .labelsHidden()
                            .textFieldStyle(.plain)
                            .onSubmit {
                                Task { await appState.performSearch(page: 1) }
                            }
                            .onChange(of: state.searchKeyword) { _, newValue in
                                Task { await appState.fetchSearchTips(for: newValue) }
                            }
                        if !state.searchKeyword.isEmpty {
                            Button {
                                state.searchKeyword = ""
                                state.searchTracks = []
                                state.searchTips = []
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .pointingHandCursor()
                            .help(s.clearSearch)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.quaternary.opacity(0.5))
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    Button(s.searchAction) {
                        Task { await appState.performSearch(page: 1) }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(appState.theme.accent)
                }

                // Source Picker
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(sourceOptions, id: \.0) { id, title in
                            Button {
                                state.searchSource = id
                                if !state.searchKeyword.isEmpty {
                                    Task { await appState.performSearch(page: 1) }
                                } else {
                                    Task { await appState.loadHotSearch() }
                                }
                            } label: {
                                Text(title)
                                    .font(.subheadline.weight(state.searchSource == id ? .semibold : .regular))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(state.searchSource == id ? appState.theme.accent : Color.secondary.opacity(0.12))
                                    .foregroundStyle(state.searchSource == id ? .white : .primary)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .pointingHandCursor()
                        }
                    }
                }

                // Search Tips
                if !state.searchTips.isEmpty && state.searchTracks.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(state.searchTips, id: \.self) { tip in
                                Button {
                                    state.searchKeyword = tip
                                    Task { await appState.performSearch(page: 1) }
                                } label: {
                                    Text(tip)
                                        .font(.caption)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(appState.theme.accent.opacity(0.12))
                                        .foregroundStyle(appState.theme.accent)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding()

            Divider()

            // Results or Empty Discovery
            if state.isSearching && state.searchTracks.isEmpty {
                Spacer()
                ProgressView(s.searchingAllSources)
                Spacer()
            } else if state.searchTracks.isEmpty {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if !state.searchHistory.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack {
                                    Label(s.searchHistory, systemImage: "clock")
                                        .font(.headline)
                                    Spacer()
                                    Button(s.clear) {
                                        appState.clearSearchHistory()
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .buttonStyle(.plain)
                                }
                                FlowTagsView(items: state.searchHistory) { kw in
                                    state.searchKeyword = kw
                                    Task { await appState.performSearch(page: 1) }
                                }
                            }
                        }

                        if !state.hotKeywords.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Label(s.hotSearch, systemImage: "flame.fill")
                                    .font(.headline)
                                    .foregroundStyle(appState.theme.accent)
                                FlowTagsView(items: state.hotKeywords) { kw in
                                    state.searchKeyword = kw
                                    Task { await appState.performSearch(page: 1) }
                                }
                            }
                        }
                    }
                    .padding()
                }
            } else {
                List {
                    ForEach(Array(state.searchTracks.enumerated()), id: \.element.id) { idx, track in
                        SongRowView(track: track, index: idx) {
                            Task {
                                await appState.player.play(track: track, inQueue: state.searchTracks)
                            }
                        }
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
                    }

                    if !state.searchTracks.isEmpty {
                        HStack {
                            Spacer()
                            Button {
                                Task { await appState.performSearch(page: state.searchPage + 1) }
                            } label: {
                                if state.isSearching {
                                    ProgressView().controlSize(.small)
                                } else {
                                    Text(s.loadMore)
                                }
                            }
                            .buttonStyle(.bordered)
                            Spacer()
                        }
                        .padding(.vertical, 8)
                        .listRowSeparator(.hidden)
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle(s.navSearch)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

private struct FlowTagsView: View {
    let items: [String]
    let onTap: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 84, maximum: 180), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(items, id: \.self) { item in
                Button {
                    onTap(item)
                } label: {
                    Text(item)
                        .font(.subheadline)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.quaternary.opacity(0.5))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .pointingHandCursor()
            }
        }
    }
}
