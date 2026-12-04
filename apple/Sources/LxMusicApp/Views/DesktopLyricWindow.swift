import SwiftUI

#if os(macOS)
import AppKit

public enum DesktopLyricFontOption: String, CaseIterable, Identifiable {
    case rounded = "system-rounded"
    case pingfang = "PingFangSC-Semibold"
    case songti = "Songti SC"
    case kaiti = "STKaiti"
    case mono = "system-mono"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .rounded: return "系统圆体"
        case .pingfang: return "苹方黑体"
        case .songti: return "宋体"
        case .kaiti: return "楷体"
        case .mono: return "等宽字体"
        }
    }

    public func swiftUIFont(size: CGFloat) -> Font {
        switch self {
        case .rounded:
            return .system(size: size, weight: .bold, design: .rounded)
        case .mono:
            return .system(size: size, weight: .bold, design: .monospaced)
        default:
            return .custom(rawValue, size: size)
        }
    }
}

public extension Color {
    init(hexString: String, fallback: Color) {
        let cleaned = hexString.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        guard Scanner(string: cleaned).scanHexInt64(&int) else {
            self = fallback
            return
        }
        if cleaned.count == 6 {
            let r = Double((int >> 16) & 0xFF) / 255.0
            let g = Double((int >> 8) & 0xFF) / 255.0
            let b = Double(int & 0xFF) / 255.0
            self = Color(red: r, green: g, blue: b)
        } else {
            self = fallback
        }
    }

    func toHexString() -> String {
        let ns = NSColor(self).usingColorSpace(.sRGB) ?? NSColor.white
        let r = Int(round(ns.redComponent * 255))
        let g = Int(round(ns.greenComponent * 255))
        let b = Int(round(ns.blueComponent * 255))
        return String(format: "#%02X%02X%02X", r, g, b)
    }
}

/// Native borderless floating NSPanel controller for reliable open/close/reopen, drag, and top pinning.
@MainActor
public final class DesktopLyricPanelController {
    public static let shared = DesktopLyricPanelController()

    private var panel: NSPanel?
    private weak var boundAppState: AppState?

    private init() {}

    public func toggle(appState: AppState) {
        if let panel, panel.isVisible {
            close(appState: appState)
        } else {
            open(appState: appState)
        }
    }

    public func open(appState: AppState) {
        boundAppState = appState
        let panel = ensurePanel(appState: appState)
        applyWindowSettings(appState: appState)
        panel.orderFrontRegardless()
        appState.isDesktopLyricOpen = true
    }

    public func close(appState: AppState? = nil) {
        panel?.orderOut(nil)
        (appState ?? boundAppState)?.isDesktopLyricOpen = false
    }

    public func snapToTop() {
        guard let panel, let screen = panel.screen ?? NSScreen.main else { return }
        let vf = screen.visibleFrame
        let frame = panel.frame
        let x = vf.midX - frame.width / 2
        let y = vf.maxY - frame.height - 6
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    public func applyWindowSettings(appState: AppState) {
        guard let panel else { return }
        let alwaysOnTop = (appState.settings.extra["lyric.alwaysOnTop"] ?? "true") == "true"
        let isLocked = appState.settings.desktop_lyric_locked
        panel.level = alwaysOnTop ? .statusBar : .normal
        panel.isMovable = !isLocked
        panel.isMovableByWindowBackground = !isLocked
        panel.ignoresMouseEvents = isLocked
    }

    private func ensurePanel(appState: AppState) -> NSPanel {
        if let existing = panel {
            return existing
        }

        let initialRect = NSRect(x: 0, y: 0, width: 680, height: 112)
        let p = NSPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel, .resizable],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .statusBar
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.isMovable = true
        p.isMovableByWindowBackground = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.minSize = NSSize(width: 420, height: 84)
        p.maxSize = NSSize(width: 1400, height: 220)

        let hosting = NSHostingView(
            rootView: DesktopLyricWindowView()
                .environment(appState)
        )
        hosting.frame = initialRect
        hosting.autoresizingMask = [.width, .height]
        p.contentView = hosting

        self.panel = p
        snapToTop()
        return p
    }
}

public struct DesktopLyricWindowView: View {
    @Environment(AppState.self) private var appState
    @State private var isHovering = false
    @State private var showStylePopover = false

    private var fontOption: DesktopLyricFontOption {
        DesktopLyricFontOption(rawValue: appState.settings.extra["lyric.font"] ?? "") ?? .rounded
    }

    private var mainColor: Color {
        if let hex = appState.settings.extra["lyric.color"], !hex.isEmpty {
            return Color(hexString: hex, fallback: appState.theme.accent)
        }
        return appState.theme.accent
    }

    private var transColor: Color {
        if let hex = appState.settings.extra["lyric.transColor"], !hex.isEmpty {
            return Color(hexString: hex, fallback: .white)
        }
        return .white.opacity(0.92)
    }

    private var bgOpacity: Double {
        Double(appState.settings.extra["lyric.bgOpacity"] ?? "") ?? 0.22
    }

    private var textOpacity: Double {
        Double(appState.settings.extra["lyric.textOpacity"] ?? "") ?? 1.0
    }

    private var isPinnedTop: Bool {
        (appState.settings.extra["lyric.alwaysOnTop"] ?? "true") == "true"
    }

    private var isLocked: Bool {
        appState.settings.desktop_lyric_locked
    }

    public var body: some View {
        let player = appState.player
        let s = appState.strings

        VStack(spacing: 4) {
            if (isHovering || showStylePopover) && !isLocked {
                HStack(spacing: 10) {
                    Button { Task { await player.playPrevious() } } label: {
                        Image(systemName: "backward.fill")
                    }
                    .help(s.previousTrack)

                    Button { player.togglePlayPause() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                    }
                    .help(player.isPlaying ? s.pause : s.play)

                    Button { Task { await player.playNext() } } label: {
                        Image(systemName: "forward.fill")
                    }
                    .help(s.nextTrack)

                    Divider().frame(height: 12)

                    Button {
                        appState.settings.desktop_lyric_font_size = max(14, appState.settings.desktop_lyric_font_size - 2)
                        appState.saveSettings()
                    } label: { Text("A-") }
                    .help(s.decreaseFontSize)

                    Button {
                        appState.settings.desktop_lyric_font_size = min(56, appState.settings.desktop_lyric_font_size + 2)
                        appState.saveSettings()
                    } label: { Text("A+") }
                    .help(s.increaseFontSize)

                    Button {
                        DesktopLyricPanelController.shared.snapToTop()
                    } label: {
                        Image(systemName: "arrow.up.to.line")
                    }
                    .help(s.snapToTop)

                    Button {
                        let next = !isPinnedTop
                        appState.settings.extra["lyric.alwaysOnTop"] = next ? "true" : "false"
                        appState.saveSettings()
                        DesktopLyricPanelController.shared.applyWindowSettings(appState: appState)
                    } label: {
                        Image(systemName: isPinnedTop ? "pin.fill" : "pin.slash")
                            .foregroundStyle(isPinnedTop ? appState.theme.accent : .white)
                    }
                    .help(isPinnedTop ? s.unpinTop : s.pinTop)

                    Button {
                        appState.settings.desktop_lyric_locked = true
                        appState.saveSettings()
                        DesktopLyricPanelController.shared.applyWindowSettings(appState: appState)
                    } label: {
                        Image(systemName: "lock.open")
                    }
                    .help(s.lockDesktopLyric)

                    Button {
                        showStylePopover.toggle()
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .foregroundStyle(.white)
                    }
                    .popover(isPresented: $showStylePopover) {
                        DesktopLyricStylePopover()
                            .environment(appState)
                            .frame(width: 290)
                    }
                    .help(s.lyricStyleSettings)

                    Divider().frame(height: 12)

                    Button {
                        DesktopLyricPanelController.shared.close(appState: appState)
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .help(s.closeDesktopLyric)
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(.black.opacity(0.68))
                .clipShape(Capsule())
            }

            Text(player.currentLyricText.isEmpty ? "LX Music Me" : player.currentLyricText)
                .font(fontOption.swiftUIFont(size: CGFloat(appState.settings.desktop_lyric_font_size)))
                .foregroundStyle(mainColor.opacity(textOpacity))
                .shadow(color: .black.opacity(0.85), radius: 3, x: 0, y: 1)
                .multilineTextAlignment(.center)
                .lineLimit(2)

            if appState.settings.show_translation && !player.currentTranslationText.isEmpty {
                Text(player.currentTranslationText)
                    .font(fontOption.swiftUIFont(size: CGFloat(appState.settings.desktop_lyric_font_size * 0.62)))
                    .foregroundStyle(transColor.opacity(textOpacity))
                    .shadow(color: .black.opacity(0.85), radius: 2, x: 0, y: 1)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity((isHovering && !isLocked) ? max(bgOpacity, 0.28) : bgOpacity))
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.15)) {
                isHovering = hovering
            }
        }
    }
}

private struct DesktopLyricStylePopover: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var state = appState

        let fontBinding = Binding<DesktopLyricFontOption>(
            get: { DesktopLyricFontOption(rawValue: state.settings.extra["lyric.font"] ?? "") ?? .rounded },
            set: {
                state.settings.extra["lyric.font"] = $0.rawValue
                appState.saveSettings()
            }
        )
        let mainColorBinding = Binding<Color>(
            get: {
                if let hex = state.settings.extra["lyric.color"], !hex.isEmpty {
                    return Color(hexString: hex, fallback: appState.theme.accent)
                }
                return appState.theme.accent
            },
            set: {
                state.settings.extra["lyric.color"] = $0.toHexString()
                appState.saveSettings()
            }
        )
        let transColorBinding = Binding<Color>(
            get: {
                if let hex = state.settings.extra["lyric.transColor"], !hex.isEmpty {
                    return Color(hexString: hex, fallback: .white)
                }
                return .white
            },
            set: {
                state.settings.extra["lyric.transColor"] = $0.toHexString()
                appState.saveSettings()
            }
        )
        let bgOpacityBinding = Binding<Double>(
            get: { Double(state.settings.extra["lyric.bgOpacity"] ?? "") ?? 0.22 },
            set: {
                state.settings.extra["lyric.bgOpacity"] = String(format: "%.2f", $0)
                appState.saveSettings()
            }
        )
        let textOpacityBinding = Binding<Double>(
            get: { Double(state.settings.extra["lyric.textOpacity"] ?? "") ?? 1.0 },
            set: {
                state.settings.extra["lyric.textOpacity"] = String(format: "%.2f", $0)
                appState.saveSettings()
            }
        )
        let fontSizeBinding = Binding<Double>(
            get: { Double(state.settings.desktop_lyric_font_size) },
            set: {
                state.settings.desktop_lyric_font_size = Float($0.rounded())
                appState.saveSettings()
            }
        )

        let s = appState.strings
        let labelPrimary = Color(nsColor: .labelColor)
        let labelSecondary = Color(nsColor: .secondaryLabelColor)

        VStack(alignment: .leading, spacing: 12) {
            Text(s.lyricStyleTitle)
                .font(.headline)
                .foregroundColor(labelPrimary)

            HStack {
                Text(s.fontStyle).font(.caption).foregroundColor(labelSecondary)
                Spacer()
                Picker("", selection: fontBinding) {
                    ForEach(DesktopLyricFontOption.allCases) { opt in
                        Text(opt.displayName).tag(opt)
                    }
                }
                .labelsHidden()
                .frame(width: 140)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(s.fontSize).font(.caption).foregroundColor(labelSecondary)
                    Spacer()
                    Text("\(Int(state.settings.desktop_lyric_font_size)) pt")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(labelPrimary)
                }
                StyledSlider(value: fontSizeBinding, in: 14...56, tint: appState.theme.accent)
            }

            HStack {
                ColorPicker(s.lyricColor, selection: mainColorBinding, supportsOpacity: false)
                    .font(.caption)
                    .foregroundColor(labelPrimary)
                Spacer()
                ColorPicker(s.transColor, selection: transColorBinding, supportsOpacity: false)
                    .font(.caption)
                    .foregroundColor(labelPrimary)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(s.bgOpacity).font(.caption).foregroundColor(labelSecondary)
                    Spacer()
                    Text("\(Int(bgOpacityBinding.wrappedValue * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(labelPrimary)
                }
                StyledSlider(value: bgOpacityBinding, in: 0...0.85, tint: appState.theme.accent)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(s.textOpacity).font(.caption).foregroundColor(labelSecondary)
                    Spacer()
                    Text("\(Int(textOpacityBinding.wrappedValue * 100))%")
                        .font(.caption.monospacedDigit())
                        .foregroundColor(labelPrimary)
                }
                StyledSlider(value: textOpacityBinding, in: 0.25...1.0, tint: appState.theme.accent)
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(s.lyricOffsetTitle).font(.caption).foregroundColor(labelSecondary)
                    Spacer()
                    let sec = appState.player.lyricOffsetMs / 1000.0
                    Text(String(format: "%+.1fs", sec))
                        .font(.caption.monospacedDigit().bold())
                        .foregroundColor(sec == 0 ? labelSecondary : appState.theme.accent)
                }
                HStack(spacing: 8) {
                    Button("-0.5s") {
                        appState.player.adjustLyricOffset(by: -500)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .pointingHandCursor()
                    .help(s.lyricDelay)

                    Button(s.reset) {
                        appState.player.resetLyricOffset()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(appState.player.lyricOffsetMs == 0)
                    .pointingHandCursor()
                    .help(s.lyricOffsetReset)

                    Button("+0.5s") {
                        appState.player.adjustLyricOffset(by: 500)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .pointingHandCursor()
                    .help(s.lyricAdvance)
                }
            }
        }
        .foregroundColor(labelPrimary)
        .buttonStyle(.automatic)
        .padding()
    }
}
#endif
