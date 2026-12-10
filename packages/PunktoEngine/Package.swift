// swift-tools-version: 6.4
import PackageDescription

/// Punkto's menu bar order engine: Thaw's engine files, linked from Thaw/, see VENDORED.md.
let package = Package(
    name: "PunktoEngine",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "PunktoEngine", targets: ["PunktoEngine"]),
    ],
    dependencies: [
        .package(path: "../MenuBarModel"),
        .package(path: "../ThawAXProvider"),
        .package(path: "../ThawConcurrency"),
        .package(path: "../ThawAX"),
        .package(path: "../ThawLayout"),
        .package(path: "../ThawCapture"),
        .package(url: "https://github.com/apple/swift-collections", from: "1.1.0"),
        .package(url: "https://github.com/thaw-app/prk-bin", exact: "1.2.23"),
        .package(url: "https://github.com/apple/swift-algorithms", exact: "1.2.1"),
        .package(url: "https://github.com/apple/swift-async-algorithms", exact: "1.1.7"),
    ],
    targets: [
        .target(
            name: "PunktoEngine",
            dependencies: [
                .product(name: "MenuBarModel", package: "MenuBarModel"),
                .product(name: "ThawAXProvider", package: "ThawAXProvider"),
                .product(name: "ThawConcurrency", package: "ThawConcurrency"),
                .product(name: "ThawAXCore", package: "ThawAX"),
                .product(name: "ThawLayout", package: "ThawLayout"),
                .product(name: "ThawCapture", package: "ThawCapture"),
                .product(name: "DequeModule", package: "swift-collections"),
                .product(name: "PlatformRuntimeKit", package: "prk-bin"),
                .product(name: "Algorithms", package: "swift-algorithms"),
                .product(name: "AsyncAlgorithms", package: "swift-async-algorithms"),
            ],
            swiftSettings: [.defaultIsolation(MainActor.self)] + concurrencyFeatures
        ),
        .testTarget(
            name: "PunktoEngineTests",
            dependencies: [
                "PunktoEngine",
                .product(name: "MenuBarModel", package: "MenuBarModel"),
            ],
            swiftSettings: [.defaultIsolation(MainActor.self)] + concurrencyFeatures
        ),
    ]
)

var concurrencyFeatures: [SwiftSetting] {
    [
        .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
        .enableUpcomingFeature("InferIsolatedConformances"),
    ]
}
