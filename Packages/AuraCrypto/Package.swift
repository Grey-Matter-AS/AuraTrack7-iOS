// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
import PackageDescription

// AuraCrypto: sealing, backup files, the recovery kit and the drop box (docs/spec/crypto.md). Filled in N5.
// Apple frameworks only, no third-party code.
let package = Package(
    name: "AuraCrypto",
    platforms: [.iOS(.v26), .watchOS(.v26)],
    products: [.library(name: "AuraCrypto", targets: ["AuraCrypto"])],
    dependencies: [
        .package(path: "../AuraVectors")
    ],
    targets: [
        .target(
            name: "AuraCrypto",
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "AuraCryptoTests",
            dependencies: [
                "AuraCrypto",
                .product(name: "AuraVectors", package: "AuraVectors"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
    ]
)
