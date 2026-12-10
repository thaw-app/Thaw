// swift-tools-version: 6.4
import PackageDescription

/// Punkto: Thaw at its most minimal, as its own app. Its code is here, apart from the Shortcuts actions in
/// App/Punkto, whose text macOS reads from the app's catalog. App/Punkto.xcodeproj bundles, signs and runs it.
let package = Package(
    name: "Punkto",
    // The views look up their text in Sources/PunktoApp/Localizable.xcstrings with bundle: .module.
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "PunktoApp", targets: ["PunktoApp"]),
    ],
    dependencies: [
        .package(path: "../MenuBarModel"),
        .package(path: "../ThawAXProvider"),
        .package(path: "../PunktoEngine"),
        .package(path: "../ThawBar"),
        .package(url: "https://github.com/thaw-app/prk-bin", exact: "1.2.23"),
        // The pinned version Thaw and ThawBar use, for the same glass controls.
        .package(url: "https://github.com/thaw-app/ThawUI", exact: "2.1.0"),
        // The range Thaw allows.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
    ],
    targets: [
        .target(
            name: "PunktoApp",
            dependencies: [
                "MenuBarModel",
                "ThawAXProvider",
                .product(name: "PunktoEngine", package: "PunktoEngine"),
                .product(name: "ThawBar", package: "ThawBar"),
                .product(name: "PlatformRuntimeKit", package: "prk-bin"),
                .product(name: "ThawUI", package: "ThawUI"),
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            swiftSettings: swiftSettings
        ),
        .testTarget(
            name: "PunktoAppTests",
            dependencies: ["PunktoApp", "MenuBarModel", .product(name: "PunktoEngine", package: "PunktoEngine"), .product(name: "ThawBar", package: "ThawBar")],
            // Tests choose their actor themselves, as they did in the app's test target.
            swiftSettings: concurrencyFeatures
        ),
    ]
)

/// The settings the app target had: main actor by default, and approachable concurrency.
var swiftSettings: [SwiftSetting] {
    [.defaultIsolation(MainActor.self)] + concurrencyFeatures
}

var concurrencyFeatures: [SwiftSetting] {
    [
        .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
        .enableUpcomingFeature("InferIsolatedConformances"),
    ]
}
