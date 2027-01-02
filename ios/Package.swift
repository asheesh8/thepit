// swift-tools-version: 6.0
import PackageDescription

// The app's rules, files, sync and server code, without its screens, so they can be tested on Linux in seconds.
// The iPhone app itself is built from ThePit.xcodeproj and doesn't use this file.
//
// With ONLY_RULES=1 it builds the rules by themselves, which fails if one of them leans on a file, a store or the
// server.
let onlyRules = Context.environment["ONLY_RULES"] != nil

let package = Package(
    name: "ThePit",
    targets: [
        .target(
            name: "ThePit",
            path: "ThePit",
            sources: onlyRules ? ["Rules"] : ["Rules", "Data"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
        + (onlyRules
            ? []
            : [
                .testTarget(
                    name: "RuleTests",
                    dependencies: ["ThePit"],
                    path: "ThePitTests",
                    // The others test screens, or something only an iPhone has.
                    sources: [
                        "DaysTests.swift", "ExampleDaysTests.swift", "LedgerTests.swift", "MarketTests.swift",
                        "OldJournalTests.swift", "SafeUpdateTests.swift", "StoreActionsTests.swift",
                        "TradeFilterTests.swift",
                    ],
                    swiftSettings: [.swiftLanguageMode(.v5)]
                ),
                // These need the throwaway server. LocalServer/test.sh starts it and runs them.
                .testTarget(
                    name: "LocalServerTests",
                    dependencies: ["ThePit"],
                    path: "LocalServer/Tests",
                    swiftSettings: [.swiftLanguageMode(.v5)]
                ),
            ])
)
