import SwiftUI
#if os(macOS)
import AppKit

@MainActor
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    var openMainWindowAction: (() -> Void)?

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        reopenMainWindow()
        return true
    }

    func reopenMainWindow() {
        let existingMain = NSApp.windows.first { win in
            !(win is NSPanel)
                && win.canBecomeMain
                && win.className != "NSStatusBarWindow"
        }
        if let win = existingMain {
            if win.isMiniaturized {
                win.deminiaturize(nil)
            }
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else {
            openMainWindowAction?()
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
            }
        }
    }
}
#endif

@main
struct LxMusicMeApp: App {
    @State private var appState = AppState()
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    @Environment(\.openWindow) private var openWindow
    #endif

    var body: some Scene {
        WindowGroup("LX Music Me", id: "main") {
            ContentView()
                .environment(appState)
                #if os(macOS)
                .frame(minWidth: 960, minHeight: 640)
                .onAppear {
                    appDelegate.openMainWindowAction = { [openWindow] in
                        openWindow(id: "main")
                    }
                }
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
            Button("显示主窗口") {
                appDelegate.openMainWindowAction = { [openWindow] in
                    openWindow(id: "main")
                }
                appDelegate.reopenMainWindow()
            }
            Divider()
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
            Menu(
                appState.player.sleepTimerBadgeText.map { "\(appState.strings.sleepTimer) (\($0))" }
                ?? appState.strings.sleepTimer
            ) {
                ForEach([15, 30, 45, 60, 90], id: \.self) { mins in
                    Button("\(mins) \(appState.strings.sleepTimerMinutesUnit)") {
                        appState.player.startSleepTimer(minutes: mins)
                    }
                }
                Divider()
                Toggle(
                    appState.strings.sleepTimerFinishCurrent,
                    isOn: Binding(
                        get: { appState.player.sleepTimerFinishCurrentTrack },
                        set: { appState.player.sleepTimerFinishCurrentTrack = $0 }
                    )
                )
                if appState.player.isSleepTimerActive {
                    Divider()
                    Button(appState.strings.cancel) {
                        appState.player.cancelSleepTimer()
                    }
                }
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
