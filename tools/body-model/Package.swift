// swift-tools-version: 6.2
// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

import PackageDescription

/// N8c.2: builds the two body figures for the 3D body map from MakeHuman's CC0 assets, with
/// Apple's frameworks only (Foundation, Model I/O, Core Graphics, ImageIO). Run by hand on a Mac;
/// not part of the app. See README.md.
let package = Package(
    name: "BodyModel",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "BodyModelKit"),
        .executableTarget(name: "body-model", dependencies: ["BodyModelKit"]),
        .testTarget(name: "BodyModelKitTests", dependencies: ["BodyModelKit"]),
    ],
    swiftLanguageModes: [.v6]
)
