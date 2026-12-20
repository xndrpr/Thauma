// swift-tools-version: 6.2
import PackageDescription

// Zero third-party dependencies. (KeyboardShortcuts was dropped: on the macOS 27 SDK its use of
// @State/#Preview needs Xcode's SwiftUIMacros plugin; the hotkey is a small Carbon wrapper instead.)
let package = Package(
    name: "Thauma",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "ThaumaCore", path: "Sources/ThaumaCore"),
        .target(name: "ThaumaUI", dependencies: ["ThaumaCore"], path: "Sources/ThaumaUI"),
        .executableTarget(name: "Thauma", dependencies: ["ThaumaCore", "ThaumaUI"], path: "Sources/Thauma"),
        .testTarget(name: "ThaumaUITests", dependencies: ["ThaumaUI", "ThaumaCore"]),
        .testTarget(name: "ThaumaCoreTests", dependencies: ["ThaumaCore"], path: "Tests/ThaumaCoreTests"),
    ]
)
