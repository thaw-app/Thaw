// swift-tools-version: 6.4

import PackageDescription

/// Reads the menu bar through Accessibility: the walk, the drawn-only recovery and the helper
/// process hookup. Shared by Thaw and Punkto so both see the bar the same way.
let package = Package(
    name: "ThawAXProvider",
    platforms: [
        .macOS(.v27),
    ],
    products: [
        .library(name: "ThawAXProvider", targets: ["ThawAXProvider"]),
    ],
    dependencies: [
        .package(path: "../MenuBarModel"),
        .package(path: "../ThawAX"),
        .package(path: "../ThawConcurrency"),
        .package(url: "https://github.com/thaw-app/prk-bin", exact: "1.2.23"),
        .package(url: "https://github.com/apple/swift-algorithms", exact: "1.2.1"),
        .package(url: "https://github.com/apple/swift-async-algorithms", exact: "1.1.7"),
    ],
    targets: [
        .target(
            name: "ThawAXProvider",
            dependencies: [
                .product(name: "MenuBarModel", package: "MenuBarModel"),
                .product(name: "ThawAXCore", package: "ThawAX"),
                .product(name: "ThawAXClient", package: "ThawAX"),
                .product(name: "ThawConcurrency", package: "ThawConcurrency"),
                .product(name: "PlatformRuntimeKit", package: "prk-bin"),
                .product(name: "Algorithms", package: "swift-algorithms"),
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .enableUpcomingFeature("NonisolatedNonsendingByDefault")]
        ),
        .testTarget(
            name: "ThawAXProviderTests",
            dependencies: ["ThawAXProvider"],
            swiftSettings: [.swiftLanguageMode(.v6), .enableUpcomingFeature("NonisolatedNonsendingByDefault")]
        ),
    ]
)
