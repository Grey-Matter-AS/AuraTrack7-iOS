// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
import PackageDescription

// AuraKit: the small AuraTrack7 UI kit. Holds only what the platform lacks (ROADMAP N3).
// No third-party code.
let package = Package(
    name: "AuraKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .watchOS(.v26)],
    products: [
        .library(name: "AuraKit", targets: ["AuraKit"])
    ],
    dependencies: [
        .package(path: "../AuraStore"),
        .package(path: "../AuraRules"),
        .package(path: "../AuraModel"),
    ],
    targets: [
        .target(
            name: "AuraKit",
            dependencies: [
                .product(name: "AuraStore", package: "AuraStore"),
                .product(name: "AuraRules", package: "AuraRules"),
                .product(name: "AuraModel", package: "AuraModel"),
            ],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
