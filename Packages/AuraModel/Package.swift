// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
import PackageDescription

// AuraModel: records, codes and the data version (docs/spec/data-model.md, codes.md). Filled in N4.
// Apple frameworks only, no third-party code.
let package = Package(
    name: "AuraModel",
    platforms: [.iOS(.v26), .watchOS(.v26)],
    products: [.library(name: "AuraModel", targets: ["AuraModel"])],
    targets: [
        .target(
            name: "AuraModel",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "AuraModelTests",
            dependencies: ["AuraModel"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
