import SwiftUI
#if os(macOS)
import AppKit
#endif

@main
struct LxMusicMeApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup("LX Music Me") {
            ContentView()
                .environment(appState)
                #if os(macOS)
                .frame(minWidth: 960, minHeight: 640)
                #endif
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandMenu("播放控制") {
                Button(appState.player.isPlaying ? "暂停" : "播放") {
                    appState.player.togglePlayPause()
                }
                .keyboardShortcut(.space, modifiers: [.command])

                Button("上一首") {
                    Task { await appState.player.playPrevious() }
                }
                .keyboardShortcut(.leftArrow, modifiers: [.command])

                Button("下一首") {
                    Task { await appState.player.playNext() }
                }
                .keyboardShortcut(.rightArrow, modifiers: [.command])
            }
        }
        #endif

        #if os(macOS)
        MenuBarExtra {
            if let track = appState.player.currentTrack {
                Text("\(track.name) - \(track.singer)")
                Divider()
            }
            Button(appState.player.isPlaying ? "暂停" : "播放") {
                appState.player.togglePlayPause()
            }
            Button("上一首") {
                Task { await appState.player.playPrevious() }
            }
            Button("下一首") {
                Task { await appState.player.playNext() }
            }
            Divider()
            Button(appState.isDesktopLyricOpen ? "关闭桌面歌词" : "打开桌面歌词") {
                DesktopLyricPanelController.shared.toggle(appState: appState)
            }
            Button(appState.settings.desktop_lyric_locked ? "解锁桌面歌词" : "锁定桌面歌词") {
                appState.settings.desktop_lyric_locked.toggle()
                appState.saveSettings()
                DesktopLyricPanelController.shared.applyWindowSettings(appState: appState)
            }
            Divider()
            Button("退出 LX Music Me") {
                NSApplication.shared.terminate(nil)
            }
        } label: {
            let line = appState.player.currentLyricText
            if appState.player.isPlaying && !line.isEmpty {
                Text("♪ \(line.prefix(22))")
            } else {
                Image(systemName: "music.note")
            }
        }
        #endif
    }
}
