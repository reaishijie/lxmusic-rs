// swift-tools-version: 5.10
import PackageDescription
import Foundation

let packageDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path
let rustLibDir = URL(fileURLWithPath: packageDir)
    .deletingLastPathComponent()
    .appendingPathComponent("target/release").path
let rustDebugLibDir = URL(fileURLWithPath: packageDir)
    .deletingLastPathComponent()
    .appendingPathComponent("target/debug").path

let useRelease = FileManager.default.fileExists(atPath: rustLibDir + "/liblx_ffi.a")
let activeRustLibDir = useRelease ? rustLibDir : rustDebugLibDir

let package = Package(
    name: "LxMusicMe",
    platforms: [
        .macOS(.v14),
        .iOS(.v17),
    ],
    products: [
        .executable(name: "LxMusicApp", targets: ["LxMusicApp"]),
        .library(name: "LxCoreFFI", targets: ["LxCoreFFI"]),
    ],
    targets: [
        .target(
            name: "CLxCoreFFI",
            path: "Sources/CLxCoreFFI",
            publicHeadersPath: "include"
        ),
        .target(
            name: "LxCoreFFI",
            dependencies: ["CLxCoreFFI"],
            path: "Sources/LxCoreFFI",
            linkerSettings: [
                .unsafeFlags(["-L", activeRustLibDir]),
                .linkedLibrary("lx_ffi"),
                .linkedLibrary("z"),
                .linkedLibrary("iconv"),
                .linkedFramework("Security"),
                .linkedFramework("SystemConfiguration"),
                .linkedFramework("CoreFoundation"),
            ]
        ),
        .executableTarget(
            name: "LxMusicApp",
            dependencies: ["LxCoreFFI"],
            path: "Sources/LxMusicApp",
            linkerSettings: [
                .linkedFramework("AVFoundation"),
                .linkedFramework("MediaPlayer"),
            ]
        ),
    ]
)
