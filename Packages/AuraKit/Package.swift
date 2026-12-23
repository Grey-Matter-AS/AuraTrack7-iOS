// swift-tools-version: 6.2
import PackageDescription

// AuraKit: the small AuraTrack7 UI kit. Holds only what the platform lacks (ROADMAP N3).
// No third-party code.
let package = Package(
    name: "AuraKit",
    platforms: [.iOS(.v26), .watchOS(.v26)],
    products: [
        .library(name: "AuraKit", targets: ["AuraKit"])
    ],
    targets: [
        .target(
            name: "AuraKit",
            swiftSettings: [.swiftLanguageMode(.v6)]
        )
    ]
)
