// swift-tools-version: 6.4

import PackageDescription

/// Small cards with a reading each, for the menu bar and for a window. It depends on nothing else here, so it can be moved out.
let package = Package(
    name: "Thwidgets",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "Thwidgets", targets: ["Thwidgets"]),
    ],
    targets: [
        .target(name: "Thwidgets", swiftSettings: [.swiftLanguageMode(.v6)]),
        .executableTarget(name: "CardBench", dependencies: ["Thwidgets"], swiftSettings: [.swiftLanguageMode(.v6)]),
        .executableTarget(name: "CardShot", dependencies: ["Thwidgets"], swiftSettings: [.swiftLanguageMode(.v6)]),
        .testTarget(name: "ThwidgetsTests", dependencies: ["Thwidgets"], swiftSettings: [.swiftLanguageMode(.v6)]),
    ]
)
