// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
import PackageDescription

// AuraModel: records, codes and the data version (docs/spec/data-model.md, codes.md).
// Apple frameworks only, no third-party code.
let package = Package(
    name: "AuraModel",
    platforms: [.iOS(.v26), .watchOS(.v26)],
    products: [.library(name: "AuraModel", targets: ["AuraModel"])],
    dependencies: [
        .package(path: "../AuraVectors")
    ],
    targets: [
        .target(
            name: "AuraModel",
            resources: [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "AuraModelTests",
            dependencies: [
                "AuraModel",
                .product(name: "AuraVectors", package: "AuraVectors"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
    ]
)
