// swift-tools-version: 6.0
import PackageDescription

// The app's own journal and sync code, without its screens, so it can be tested on Linux against a real server.
let package = Package(
    name: "LocalServer",
    targets: [
        .target(name: "ThePit", path: "Sources", swiftSettings: [.swiftLanguageMode(.v5)]),
        .testTarget(
            name: "LocalServerTests",
            dependencies: ["ThePit"],
            path: "Tests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
