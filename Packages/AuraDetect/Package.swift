// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
import PackageDescription

// AuraDetect: the rule-based detector for generalised tonic-clonic seizures and its replay bench
// (N9, the rest). Hidden in released apps behind a release flag until regulatory approval.
// Apple frameworks only, no third-party code.
let package = Package(
    name: "AuraDetect",
    platforms: [.iOS(.v26), .watchOS(.v26), .macOS(.v26)],
    products: [.library(name: "AuraDetect", targets: ["AuraDetect"])],
    targets: [
        .target(
            name: "AuraDetect",
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]),
        .testTarget(
            name: "AuraDetectTests", dependencies: ["AuraDetect"],
            swiftSettings: [.swiftLanguageMode(.v6), .treatAllWarnings(as: .error)]),
    ]
)
