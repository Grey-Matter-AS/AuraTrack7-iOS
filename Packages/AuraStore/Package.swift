// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
import PackageDescription

// AuraStore: the secure store: records, change log, merge (docs/spec/merge.md). Filled in N5.
// Apple frameworks only, no third-party code.
let package = Package(
    name: "AuraStore",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "AuraStore", targets: ["AuraStore"])],
    dependencies: [
        .package(path: "../AuraModel"),
        .package(path: "../AuraCrypto"),
        .package(path: "../AuraRules"),
        .package(path: "../AuraVectors"),
    ],
    targets: [
        .target(
            name: "AuraStore",
            dependencies: [
                .product(name: "AuraModel", package: "AuraModel"),
                .product(name: "AuraCrypto", package: "AuraCrypto"),
                .product(name: "AuraRules", package: "AuraRules"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "AuraStoreTests",
            dependencies: [
                "AuraStore",
                .product(name: "AuraModel", package: "AuraModel"),
                .product(name: "AuraRules", package: "AuraRules"),
                .product(name: "AuraVectors", package: "AuraVectors"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
    ]
)
