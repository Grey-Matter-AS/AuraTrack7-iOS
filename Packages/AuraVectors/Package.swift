// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
import PackageDescription

// AuraVectors: carries the specification's test vectors (docs/spec) as JSON resources and
// loads them for any test target (ROADMAP N2, decision D-25). Foundation only, no third-party code.
let package = Package(
    name: "AuraVectors",
    platforms: [.iOS(.v26), .watchOS(.v26)],
    products: [
        .library(name: "AuraVectors", targets: ["AuraVectors"])
    ],
    targets: [
        .target(
            name: "AuraVectors",
            resources: [.copy("Vectors")],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "AuraVectorsTests",
            dependencies: ["AuraVectors"],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]
        ),
    ]
)
