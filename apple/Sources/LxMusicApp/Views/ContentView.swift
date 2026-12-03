import SwiftUI
#if os(macOS)
import AppKit
#endif

public struct ContentView: View {
    @Environment(AppState.self) private var appState

    public var body: some View {
        @Bindable var state = appState

        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                #if os(macOS)
                HStack(spacing: 0) {
                    // Clean flush macOS sidebar with unified vertical divider from top to bottom
                    VStack(alignment: .leading, spacing: 0) {
                        // Traffic-light safe area + subtle brand header
                        HStack(spacing: 8) {
                            Spacer()
                        }
                        .frame(height: 36)

                        VStack(spacing: 4) {
                            ForEach(SidebarTab.allCases) { tab in
                                let isSelected = state.selectedTab == tab
                                Button {
                                    state.selectedTab = tab
                                } label: {
                                    HStack(spacing: 10) {
                                        Image(systemName: tab.iconName)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 15, height: 15)
                                            .fontWeight(.medium)
                                            .foregroundStyle(isSelected ? Color.white : Color.secondary)
                                            .frame(width: 20, height: 20, alignment: .center)
                                        Text(tabTitle(tab, s: appState.strings))
                                            .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                                            .foregroundStyle(isSelected ? Color.white : Color.primary)
                                        Spacer()
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(isSelected ? appState.theme.accent : Color.clear)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .pointingHandCursor()
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 4)

                        Spacer()
                    }
                    .frame(width: 196)
                    .background(.ultraThinMaterial)

                    Divider()

                    // Main detail content
                    tabContent(state.selectedTab)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .ignoresSafeArea(.container, edges: .top)
                #else
                TabView(selection: $state.selectedTab) {
                    ForEach(SidebarTab.allCases) { tab in
                        NavigationStack {
                            tabContent(tab)
                        }
                        .tabItem {
                            Label(tabTitle(tab, s: appState.strings), systemImage: tab.iconName)
                        }
                        .tag(tab)
                    }
                }
                #endif

                Divider()
                PlayerBarView()
            }

            if let toast = state.toastMessage {
                Text(toast)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(.black.opacity(0.82))
                    .clipShape(Capsule())
                    .shadow(radius: 8)
                    .padding(.top, 14)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.28), value: state.toastMessage)
        .tint(appState.theme.accent)
        #if os(macOS)
        .onAppear {
            GlobalScrollbarManager.shared.start()
        }
        .onChange(of: state.selectedTab) { _, _ in
            GlobalScrollbarManager.shared.enforceNow()
        }
        #endif
        .sheet(isPresented: $state.showNowPlaying) {
            NowPlayingView()
                .environment(appState)
                #if os(macOS)
                .frame(minWidth: 820, minHeight: 560)
                #endif
        }
        .sheet(isPresented: $state.showSleepTimerSheet) {
            SleepTimerView()
                .environment(appState)
                #if os(iOS)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
                #endif
        }
    }

    private func tabTitle(_ tab: SidebarTab, s: AppStrings) -> String {
        switch tab {
        case .search: return s.navSearch
        case .leaderboard: return s.navLeaderboard
        case .songList: return s.navSongList
        case .myPlaylists: return s.navMyPlaylists
        case .downloads: return s.navDownloads
        case .settings: return s.navSettings
        }
    }

    @ViewBuilder
    private func tabContent(_ tab: SidebarTab) -> some View {
        switch tab {
        case .search:
            SearchView()
        case .leaderboard:
            LeaderboardView()
        case .songList:
            SongListSquareView()
        case .myPlaylists:
            MyPlaylistsView()
        case .downloads:
            DownloadsView()
        case .settings:
            SettingsView()
        }
    }
}

#if os(macOS)
/// Globally enforces borderless overlay scrollbars across all windows, sheets, popovers, and lazily loaded lists.
@MainActor
final class GlobalScrollbarManager {
    static let shared = GlobalScrollbarManager()

    private var started = false
    private var scheduled = false

    func start() {
        guard !started else {
            enforceNow()
            return
        }
        started = true
        let nc = NotificationCenter.default
        let names: [Notification.Name] = [
            NSWindow.didUpdateNotification,
            NSWindow.didBecomeKeyNotification,
            NSScrollView.willStartLiveScrollNotification,
            NSScrollView.didLiveScrollNotification,
        ]
        for name in names {
            nc.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.scheduleEnforce()
                }
            }
        }
        enforceNow()
    }

    func enforceNow() {
        for window in NSApp.windows {
            if let root = window.contentView {
                applyRecursively(to: root)
            }
        }
    }

    private func scheduleEnforce() {
        guard !scheduled else { return }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self else { return }
            self.scheduled = false
            self.enforceNow()
        }
    }

    private func applyRecursively(to view: NSView) {
        if let scrollView = view as? NSScrollView {
            if scrollView.scrollerStyle != .overlay {
                scrollView.scrollerStyle = .overlay
                scrollView.autohidesScrollers = true
                scrollView.tile()
            } else if !scrollView.autohidesScrollers {
                scrollView.autohidesScrollers = true
            }
        }
        for sub in view.subviews {
            applyRecursively(to: sub)
        }
    }
}
#endif
