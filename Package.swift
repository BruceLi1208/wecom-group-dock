// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "WeComGroupDock",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "WeComGroupDockCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(name: "WeComGroupDock", dependencies: ["WeComGroupDockCore"]),
        .testTarget(name: "WeComGroupDockTests", dependencies: ["WeComGroupDockCore"])
    ]
)
