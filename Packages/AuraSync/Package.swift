// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
import PackageDescription

// AuraSync: the Care Circle (N16) and the sealed alerts (N17): Care Circle keys, the sync protocol
// (docs/spec/sync.md), updates by QR code or file, and the alert format the relay passes on
// (docs/spec/relay.md). Apple frameworks only, no third-party code.
let package = Package(
    name: "AuraSync",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "AuraSync", targets: ["AuraSync"])],
    dependencies: [
        .package(path: "../AuraModel"),
        .package(path: "../AuraCrypto"),
        .package(path: "../AuraStore"),
        .package(path: "../AuraRules"),
        .package(path: "../AuraVectors"),
    ],
    targets: [
        .target(
            name: "AuraSync",
            dependencies: [
                .product(name: "AuraModel", package: "AuraModel"),
                .product(name: "AuraCrypto", package: "AuraCrypto"),
                .product(name: "AuraStore", package: "AuraStore"),
                .product(name: "AuraRules", package: "AuraRules"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "AuraSyncTests",
            dependencies: [
                "AuraSync",
                .product(name: "AuraModel", package: "AuraModel"),
                .product(name: "AuraCrypto", package: "AuraCrypto"),
                .product(name: "AuraStore", package: "AuraStore"),
                .product(name: "AuraVectors", package: "AuraVectors"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
    ]
)
