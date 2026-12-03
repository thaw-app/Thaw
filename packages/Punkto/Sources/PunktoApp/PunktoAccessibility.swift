//
//  PunktoAccessibility.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit
import PunktoEngine
import ThawAXProvider

/// Punkto reads the menu bar through Accessibility, with the same reader Thaw uses.
enum PunktoAccessibility {
    /// Points the reader and the kit's recovery of items no app publishes at Punkto. Screen
    /// Recording is not part of Punkto, so the recovery has no hosting surface to read.
    static func prepare() {
        var configuration = AXProviderConfiguration()
        configuration.menuBarHeight = {
            NSScreen.screens
                .compactMap { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID }
                .compactMap { WindowInfo.menuBarWindow(for: $0)?.bounds.height }
                .max()
        }
        // The order engine saves the section order in its own suite, never in Punkto's settings.
        let own = Bundle.main.bundleIdentifier
        configuration.savedOrder = { SavedSectionOrderDefaults.read(from: PunktoOrderEngine.defaults(forOwnBundleID: own)) }
        configuration.formerHosts = { UnseenMenuBarHosts.formerHosts(in: PunktoOrderEngine.defaults(forOwnBundleID: own)) }
        AXProviderConfiguration.install(configuration)
        PositionStoreItemSource.environment = PositionStoreItemSource.Environment(
            readHostingSurface: { _, _ in nil },
            syntheticWindowID: { namespace, title, instanceIndex in
                MenuBarItemAXProvider.syntheticWindowID(namespace: namespace, title: title, instanceIndex: instanceIndex)
            }
        )
    }

    static var isGranted: Bool {
        AXHelpers.isProcessTrusted()
    }

    private static var watch: Task<Void, Never>?

    /// Whether the system prompt has already been shown to this app.
    static func wasAsked(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: PunktoSettings.accessibilityAskedKey)
    }

    /// Opens the Accessibility list in System Settings. macOS shows its own prompt only once per
    /// app, so after that this is the only way to the switch.
    static func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else { return }
        NSWorkspace.shared.open(url)
    }

    /// From macOS 27.3 the pane is System & App Protection Override, and an app that asks isn't added
    /// to it: the user adds it from + › Recently Requested.
    nonisolated static func addsByHand(
        on version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> Bool {
        (version.majorVersion, version.minorVersion) >= (27, 3)
    }

    /// Asks as Thaw does: the system prompt once, System Settings after that, then polls and calls
    /// `granted` on the grant. Runs in the menu bar process, which stays alive while Settings has focus.
    static func request(defaults: UserDefaults = .standard, granted: @escaping @MainActor () -> Void) {
        guard !isGranted else {
            granted()
            return
        }
        if addsByHand() {
            // Each ask keeps Punkto under Recently Requested; the pane opens behind the prompt.
            defaults.set(true, forKey: PunktoSettings.accessibilityAskedKey)
            AXHelpers.isProcessTrusted(prompt: true)
            openSettings()
        } else if wasAsked(in: defaults) {
            openSettings()
        } else {
            defaults.set(true, forKey: PunktoSettings.accessibilityAskedKey)
            AXHelpers.isProcessTrusted(prompt: true)
        }
        watch?.cancel()
        watch = Task {
            // Three minutes, as Thaw polls; Settings returns are caught by the app becoming active.
            for _ in 0 ..< 60 {
                try? await Task.sleep(for: .seconds(3))
                if Task.isCancelled { return }
                if isGranted {
                    granted()
                    return
                }
            }
        }
    }
}
