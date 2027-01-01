// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgentPresence",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PresenceCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(name: "AgentPresence", dependencies: ["PresenceCore"]),
        .testTarget(name: "PresenceCoreTests", dependencies: ["PresenceCore"]),
    ]
)
