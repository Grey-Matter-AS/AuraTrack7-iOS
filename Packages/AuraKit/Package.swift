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
        .library(name: "AuraKit", targets: ["AuraKit"]),
        // The Notification Service Extension's small library: opens a sealed alert (N17).
        .library(name: "AuraNotify", targets: ["AuraNotify"]),
        // The Watch control's intent alone, for the Watch widget extension (N9).
        .library(name: "AuraWatchControl", targets: ["AuraWatchControl"]),
        // The body figures of the 3D body map (N8c, about 4.5 MB): linked only to the iPhone and
        // iPad app, so the Watch app and the widgets do not carry them.
        .library(name: "AuraBodyModel", targets: ["AuraBodyModel"]),
    ],
    dependencies: [
        .package(path: "../AuraStore"),
        .package(path: "../AuraRules"),
        .package(path: "../AuraModel"),
        .package(path: "../AuraReports"),
        .package(path: "../AuraSync"),
        .package(path: "../AuraCrypto"),
        .package(path: "../AuraDetect"),
    ],
    targets: [
        .target(
            name: "AuraKit",
            dependencies: [
                .product(name: "AuraStore", package: "AuraStore"),
                .product(name: "AuraRules", package: "AuraRules"),
                .product(name: "AuraModel", package: "AuraModel"),
                .product(name: "AuraReports", package: "AuraReports"),
                .product(name: "AuraSync", package: "AuraSync"),
                .product(name: "AuraDetect", package: "AuraDetect"),
                "AuraNotify",
                "AuraWatchControl",
            ],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
        .target(
            name: "AuraNotify",
            dependencies: [
                .product(name: "AuraSync", package: "AuraSync"),
                .product(name: "AuraCrypto", package: "AuraCrypto"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
        .target(
            name: "AuraWatchControl",
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
        .target(
            name: "AuraBodyModel",
            dependencies: ["AuraKit"],
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
    ]
)
