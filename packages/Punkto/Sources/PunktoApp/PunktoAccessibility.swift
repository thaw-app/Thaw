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

    /// The System Settings section that grants it, which macOS 27 renamed twice.
    nonisolated enum Pane: Equatable {
        case accessibility
        /// macOS 27.0 to 27.2: Device Control and Data Access.
        case deviceControl
        /// macOS 27.3 and later: System & App Protection Override. Asking adds nothing to it, so
        /// the user adds Punkto with +, and may limit it to chosen apps.
        case protectionOverride
    }

    nonisolated static func pane(
        on version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion
    ) -> Pane {
        switch (version.majorVersion, version.minorVersion) {
        case let (major, minor) where (major, minor) >= (27, 3): .protectionOverride
        case let (major, _) where major >= 27: .deviceControl
        default: .accessibility
        }
    }

    /// Full access. Punkto reads every app's menu bar items, so a grant limited to chosen apps
    /// doesn't count.
    static var isGranted: Bool {
        AXHelpers.isProcessTrusted() && hasAllApps
    }

    /// In the list, but added with Choose Apps: macOS still reports it as trusted.
    static var isLimited: Bool {
        AXHelpers.isProcessTrusted() && !hasAllApps
    }

    /// The 27.3 check that passes only for Override System Protections. The key isn't in the SDK yet.
    private static var hasAllApps: Bool {
        guard pane() == .protectionOverride else { return true }
        return AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionTargetBundleIdentifier": "*"] as CFDictionary)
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

    /// Asks as Thaw does: the system prompt once, System Settings after that, then polls and calls
    /// `granted` on the grant. Runs in the menu bar process, which stays alive while Settings has focus.
    static func request(defaults: UserDefaults = .standard, granted reportGranted: @escaping @MainActor () -> Void) {
        // The guide and the poll below can both see the grant.
        let granted = once(reportGranted)
        guard !isGranted else {
            PunktoModel.log.info("access: already granted")
            granted()
            return
        }
        PunktoModel.log.info("access: requested, pane \(String(describing: pane()), privacy: .public), limited \(isLimited)")
        if pane() == .protectionOverride || wasAsked(in: defaults) {
            // The prompt shows nothing and adds nothing on 27.3, and only once before it: the guide
            // walks the user through Settings instead.
            defaults.set(true, forKey: PunktoSettings.accessibilityAskedKey)
            PunktoAccessGuide.shared.present(onGranted: granted)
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

    /// Runs `action` the first time it's called, and never again.
    static func once(_ action: @escaping @MainActor () -> Void) -> @MainActor () -> Void {
        let ran = Flag()
        return {
            guard !ran.isSet else { return }
            ran.isSet = true
            action()
        }
    }

    private final class Flag {
        var isSet = false
    }
}
