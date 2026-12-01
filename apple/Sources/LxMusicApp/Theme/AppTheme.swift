import SwiftUI
#if os(macOS)
import AppKit
#endif

#if os(macOS)
private final class PointingHandNSView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(bounds, cursor: .pointingHand)
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.pointingHand.set()
    }
}

private struct PointingHandCursorBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> PointingHandNSView {
        let view = PointingHandNSView()
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }

    func updateNSView(_ nsView: PointingHandNSView, context: Context) {
        nsView.window?.invalidateCursorRects(for: nsView)
    }
}
#endif

public extension View {
    @ViewBuilder
    func pointingHandCursor() -> some View {
        #if os(macOS)
        self.background(PointingHandCursorBackground())
        #else
        self
        #endif
    }
}

public struct AppIconOption: Identifiable, Hashable {
    public let id: String
    public let name: String

    public static let allIcons: [AppIconOption] = [
        AppIconOption(id: "emerald", name: "翡翠音符"),
        AppIconOption(id: "vinyl", name: "黑胶唱片"),
        AppIconOption(id: "ocean", name: "深海声波"),
        AppIconOption(id: "twilight", name: "暮光极光"),
        AppIconOption(id: "sakura", name: "樱花旋律"),
    ]

    #if os(macOS)
    public func loadNSImage() -> NSImage? {
        if let resUrl = Bundle.main.resourceURL?.appendingPathComponent("AppIcons/\(id).png"),
           let img = NSImage(contentsOf: resUrl) {
            return img
        }
        let devPath = "/Users/yonghuili/Desktop/learn/lx-music-me/apple/Resources/AppIcons/\(id).png"
        return NSImage(contentsOfFile: devPath)
    }

    @MainActor
    public static func applyDockIcon(id: String) {
        let target = allIcons.first(where: { $0.id == id }) ?? allIcons[0]
        if let img = target.loadNSImage() {
            NSApplication.shared.applicationIconImage = img
        }
    }
    #endif
}

/// Unified SF Symbol sizing tokens across the entire app.
public enum AppIconSize {
    public static let sidebar: CGFloat = 15
    public static let sidebarBox: CGFloat = 20
    public static let rowAction: CGFloat = 14
    public static let rowActionBox: CGFloat = 24
    public static let playerControl: CGFloat = 16
    public static let playerControlBox: CGFloat = 28
    public static let playerPrimary: CGFloat = 34
    public static let nowPlayingControl: CGFloat = 20
    public static let nowPlayingControlBox: CGFloat = 36
    public static let nowPlayingPrimary: CGFloat = 52
}

public struct AppTheme: Identifiable, Hashable {
    public let id: String
    public let name: String
    public let accent: Color
    public let accentSecondary: Color
    public let gradientColors: [Color]

    public static let allThemes: [AppTheme] = [
        AppTheme(
            id: "emerald",
            name: "翡翠绿 (LX 经典)",
            accent: Color(red: 0.16, green: 0.72, blue: 0.53),
            accentSecondary: Color(red: 0.10, green: 0.56, blue: 0.44),
            gradientColors: [Color(red: 0.08, green: 0.30, blue: 0.24), Color(red: 0.04, green: 0.12, blue: 0.10)]
        ),
        AppTheme(
            id: "ocean",
            name: "深海蓝",
            accent: Color(red: 0.20, green: 0.56, blue: 0.96),
            accentSecondary: Color(red: 0.12, green: 0.40, blue: 0.80),
            gradientColors: [Color(red: 0.08, green: 0.20, blue: 0.38), Color(red: 0.04, green: 0.08, blue: 0.16)]
        ),
        AppTheme(
            id: "twilight",
            name: "暮光紫",
            accent: Color(red: 0.58, green: 0.40, blue: 0.95),
            accentSecondary: Color(red: 0.42, green: 0.28, blue: 0.78),
            gradientColors: [Color(red: 0.22, green: 0.12, blue: 0.36), Color(red: 0.08, green: 0.05, blue: 0.14)]
        ),
        AppTheme(
            id: "sakura",
            name: "樱花粉",
            accent: Color(red: 0.94, green: 0.42, blue: 0.60),
            accentSecondary: Color(red: 0.78, green: 0.28, blue: 0.48),
            gradientColors: [Color(red: 0.34, green: 0.12, blue: 0.20), Color(red: 0.12, green: 0.05, blue: 0.08)]
        ),
        AppTheme(
            id: "amber",
            name: "琥珀金",
            accent: Color(red: 0.95, green: 0.64, blue: 0.20),
            accentSecondary: Color(red: 0.78, green: 0.48, blue: 0.12),
            gradientColors: [Color(red: 0.32, green: 0.20, blue: 0.08), Color(red: 0.12, green: 0.08, blue: 0.04)]
        ),
    ]

    public static func resolve(_ id: String) -> AppTheme {
        allThemes.first(where: { $0.id == id }) ?? allThemes[0]
    }
}
