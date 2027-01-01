// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
import PackageDescription

// AuraReports: report numbers and layouts. Filled in N14.
// Apple frameworks only, no third-party code.
let package = Package(
    name: "AuraReports",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "AuraReports", targets: ["AuraReports"])],
    dependencies: [
        .package(path: "../AuraModel"),
        .package(path: "../AuraRules"),
        .package(path: "../AuraVectors"),
    ],
    targets: [
        .target(
            name: "AuraReports",
            dependencies: [
                .product(name: "AuraModel", package: "AuraModel"),
                .product(name: "AuraRules", package: "AuraRules"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "AuraReportsTests",
            dependencies: [
                "AuraReports",
                .product(name: "AuraModel", package: "AuraModel"),
                .product(name: "AuraRules", package: "AuraRules"),
                .product(name: "AuraVectors", package: "AuraVectors"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
    ]
)
