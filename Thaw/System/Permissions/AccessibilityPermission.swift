//
//  AccessibilityPermission.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import ApplicationServices
import SwiftUI
import ThawAXProvider

// MARK: - AccessibilityPermission

/// The Accessibility permission, required for Thaw to detect, move, and
/// interact with menu bar items on the user's behalf.
final class AccessibilityPermission: Permission {
    init(stub: PermissionStub? = nil) {
        super.init(
            title: String(localized: "Accessibility"),
            iconName: "accessibility",
            iconColor: .blue,
            details: [
                String(localized: "Detect the menu bar items on your Mac and where they're positioned."),
                String(localized: "Move menu bar items to rearrange or hide them."),
                String(localized: "Click menu bar items on your behalf, such as when using the search bar."),
            ],
            summary: String(localized: "See and move your menu bar items."),
            declinedHint: AccessibilitySettingsPane.declinedHint(),
            pendingHint: { AccessibilitySettingsPane.isLimited ? AccessibilitySettingsPane.limitedHint() : nil },
            isRequired: true,
            settingsURL: URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"),
            check: {
                AccessibilitySettingsPane.isGranted
            },
            request: { completion in
                // Before macOS 27.3 the prompt returns before the person answers, so untrusted means prompted, not yet
                // refused. From 27.3 asking shows nothing, so System Settings opens at the list. Asking still puts Thaw
                // among the recently requested apps there.
                let trusted = AXHelpers.isProcessTrusted(prompt: true)
                completion(trusted && AccessibilitySettingsPane.isGranted, !trusted && AccessibilitySettingsPane.current().showsPrompt)
            },
            stub: stub
        )
    }
}

// MARK: - AccessibilitySettingsPane

/// The System Settings list that holds the Accessibility grant: System & App Protection Override from macOS 27.3,
/// where the grant can be limited to chosen apps.
enum AccessibilitySettingsPane: Equatable {
    case accessibility
    case protectionOverride

    static func current(on version: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) -> Self {
        (version.majorVersion, version.minorVersion) >= (27, 3) ? .protectionOverride : .accessibility
    }

    /// Whether asking for the grant shows a prompt. From macOS 27.3 the person adds the app to the list by hand.
    var showsPrompt: Bool {
        self == .accessibility
    }

    /// Trusted for every app. Thaw reads every app's menu bar items, so a grant limited to
    /// chosen apps doesn't count.
    static var isGranted: Bool {
        AXHelpers.isProcessTrusted() && grantsAllApps
    }

    /// In the list, but limited to chosen apps: macOS still reports it as trusted.
    static var isLimited: Bool {
        AXHelpers.isProcessTrusted() && !grantsAllApps
    }

    /// The 27.3 check that passes only with Control Your Entire Mac and All Apps. The key isn't in the SDK yet.
    private static var grantsAllApps: Bool {
        guard current() == .protectionOverride else { return true }
        return AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionTargetBundleIdentifier": "*"] as CFDictionary)
    }

    /// What the permissions window says after a decline, naming what System Settings shows.
    static func declinedHint(
        on pane: Self = current(),
        appName: String = Constants.displayName,
        text: (SettingsText) -> String = { $0.systemSettings }
    ) -> String {
        let list = "\(text(.privacyAndSecurity)) \(Constants.menuArrow) \(text(.accessibilityList(pane)))"
        return switch pane {
        case .accessibility:
            String(localized: "Turn on \(appName) in \(list).")
        case .protectionOverride:
            String(localized: "In \(list), click +, choose \(appName), then \(text(.overrideProtections)). In macOS's warning, click OK on each item, then \(text(.allowOverride)). \(appName) uses this only for your menu bar.")
        }
    }

    /// What the permissions window says while the grant is limited to chosen apps.
    static func limitedHint(
        appName: String = Constants.displayName,
        text: (SettingsText) -> String = { $0.systemSettings }
    ) -> String {
        let list = "\(text(.privacyAndSecurity)) \(Constants.menuArrow) \(text(.accessibilityList(.protectionOverride)))"
        return String(localized: "\(appName) can control only some apps. In \(list), click ⓘ next to \(appName) and turn on \(text(.controlEntireMac)).")
    }
}

/// Words System Settings shows, read from its Privacy & Security section in the person's
/// language, so the hints match the screen.
enum SettingsText: Equatable {
    case privacyAndSecurity
    case accessibilityList(AccessibilitySettingsPane)
    case overrideProtections
    case allowOverride
    case controlEntireMac

    private static let privacySection = Bundle(path: "/System/Library/ExtensionKit/Extensions/SecurityPrivacyExtension.appex")

    var systemSettings: String {
        let found = Self.privacySection?.localizedString(forKey: key, value: "", table: table)
        guard let found, !found.isEmpty, found != key else { return fallback }
        return found
    }

    private var key: String {
        switch self {
        case .privacyAndSecurity: "CFBundleDisplayName"
        case .accessibilityList: "ACCESSIBILITY"
        case .overrideProtections: "ACCESSIBILITY_ADD_BYPASS"
        case .allowOverride: "ACCESSIBILITY_BYPASS_ALLOW"
        case .controlEntireMac: "ACCESSIBILITY_DESTINATIONS_GLOBAL_SWITCH"
        }
    }

    private var table: String {
        self == .privacyAndSecurity ? "InfoPlist" : "Localizable"
    }

    /// Used when this macOS doesn't have the key.
    private var fallback: String {
        switch self {
        case .privacyAndSecurity: String(localized: "Privacy & Security")
        case .accessibilityList(.accessibility): String(localized: "Accessibility")
        case .accessibilityList(.protectionOverride): String(localized: "System & App Protection Override")
        case .overrideProtections: String(localized: "Override System Protections")
        case .allowOverride: String(localized: "Allow System & App Protection Override")
        case .controlEntireMac: String(localized: "Control Your Entire Mac and All Apps")
        }
    }
}
