// swift-tools-version: 6.4

import PackageDescription

/// The Thaw Bar: the panel that shows a menu bar section's items under the menu bar.
/// The app that hosts it supplies the items (ThawBarSource) and its settings, look and hooks (ThawBarHost).
let package = Package(
    name: "ThawBar",
    platforms: [
        .macOS(.v27),
    ],
    products: [
        .library(name: "ThawBar", targets: ["ThawBar"]),
    ],
    dependencies: [
        .package(path: "../MenuBarModel"),
        .package(path: "../ThawConcurrency"),
        .package(url: "https://github.com/thaw-app/ThawUI", exact: "2.0.0"),
    ],
    targets: [
        .target(
            name: "ThawBar",
            dependencies: [
                .product(name: "MenuBarModel", package: "MenuBarModel"),
                .product(name: "ThawConcurrency", package: "ThawConcurrency"),
                .product(name: "ThawUI", package: "ThawUI"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
                // The app builds with MainActor default isolation and approachable concurrency;
                // the bar's code relies on both, so the package matches them.
                .defaultIsolation(MainActor.self),
                .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
                .enableUpcomingFeature("InferIsolatedConformances"),
            ]
        ),
    ]
)
