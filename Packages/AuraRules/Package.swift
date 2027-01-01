// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
import PackageDescription

// AuraRules: the clinical rules: emergency plan, lengths, clusters, ILAE 2025, doses, dates, recording (docs/spec/rules.md, recording.md). Filled in N4.
// Apple frameworks only, no third-party code.
let package = Package(
    name: "AuraRules",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "AuraRules", targets: ["AuraRules"])],
    dependencies: [
        .package(path: "../AuraModel"),
        .package(path: "../AuraVectors"),
    ],
    targets: [
        .target(
            name: "AuraRules",
            dependencies: [
                .product(name: "AuraModel", package: "AuraModel")
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "AuraRulesTests",
            dependencies: [
                "AuraRules",
                .product(name: "AuraModel", package: "AuraModel"),
                .product(name: "AuraVectors", package: "AuraVectors"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
    ]
)
