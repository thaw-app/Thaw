//
//  SettingsURIHandler.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// Handles settings manipulation via thaw:// URLs with whitelist-based security.
@MainActor
enum SettingsURIHandler {
    static let diagLog = DiagLog(category: "SettingsURIHandler")

    /// Tests use a private center so fixture writes cannot reach the running app's settings models.
    static var settingsChangeNotificationCenter = NotificationCenter.default

    /// Tests swap these so a response never opens a URL or reaches another process.
    /// A response for a sender opens only with that sender's own app; see CallbackRecipient.
    static var openCallbackURL: (URL, SettingsURISender?) -> Bool = { CallbackRecipient.open($0, answering: $1) }
    static var postBroadcastJSON: (String) -> Void = { json in
        DistributedNotificationCenter.default().postNotificationName(
            .settingsURIGetResponse,
            object: nil,
            userInfo: ["json": json],
            deliverImmediately: true
        )
    }

    /// Keep global allow-lists, Defaults.Key mappings, and bounds together to prevent drift.
    /// Per-display settings live in DisplaySettingsManager and PerDisplayURIKeys instead.
    struct SettingURIEntry {
        let defaultsKey: Defaults.Key
        let kind: Kind
        let isWritable: Bool

        var isBoolean: Bool {
            if case .boolean = kind {
                return true
            }
            return false
        }
    }

    /// Unset keys read registered Defaults values; SettingsURIKeyTableTests ensures every global table key is registered.
    static let keyTable: [String: SettingURIEntry] = generalKeyTable.merging([
        // MARK: - Advanced

        "enableAlwaysHiddenSection": SettingURIEntry(defaultsKey: .enableAlwaysHiddenSection, kind: .boolean, isWritable: true),
        "showAllSectionsOnUserDrag": SettingURIEntry(defaultsKey: .showAllSectionsOnUserDrag, kind: .boolean, isWritable: true),
        "hideApplicationMenus": SettingURIEntry(defaultsKey: .hideApplicationMenus, kind: .boolean, isWritable: true),
        "enableSecondaryContextMenu": SettingURIEntry(defaultsKey: .enableSecondaryContextMenu, kind: .boolean, isWritable: true),
        "showMenuBarTooltips": SettingURIEntry(defaultsKey: .showMenuBarTooltips, kind: .boolean, isWritable: true),
        "showOnHoverDelay": SettingURIEntry(defaultsKey: .showOnHoverDelay, kind: .double(min: 0, max: 5), isWritable: true),
        "tooltipDelay": SettingURIEntry(defaultsKey: .tooltipDelay, kind: .double(min: 0, max: 5), isWritable: true),
        "iconRefreshInterval": SettingURIEntry(defaultsKey: .iconRefreshInterval, kind: .double(min: 0, max: 5), isWritable: true),
        "menuBarOrderFulfillmentTimeout": SettingURIEntry(defaultsKey: .menuBarOrderFulfillmentTimeout, kind: .double(min: 1, max: 15), isWritable: true),
        "autoZenWhileSharingScreen": SettingURIEntry(defaultsKey: .autoZenWhileSharingScreen, kind: .boolean, isWritable: true),
        "enableDiagnosticLogging": SettingURIEntry(defaultsKey: .enableDiagnosticLogging, kind: .boolean, isWritable: true),
        "enableMenuBarItemOverflow": SettingURIEntry(defaultsKey: .enableMenuBarItemOverflow, kind: .boolean, isWritable: true),
        "enableExperimentalSystemItemHiding": SettingURIEntry(defaultsKey: .enableExperimentalSystemItemHiding, kind: .boolean, isWritable: false),
        "enableExperimentalOverflowPrevention": SettingURIEntry(defaultsKey: .enableExperimentalOverflowPrevention, kind: .boolean, isWritable: true),
        "alwaysUseAppIconForMenuBarItems": SettingURIEntry(defaultsKey: .alwaysUseAppIconForMenuBarItems, kind: .boolean, isWritable: true),
        "captureHiddenItemsAutomatically": SettingURIEntry(defaultsKey: .captureHiddenItemsAutomatically, kind: .boolean, isWritable: true),
        "enableMenuBarItemDescenders": SettingURIEntry(defaultsKey: .enableMenuBarItemDescenders, kind: .boolean, isWritable: true),
        "enableSwapBar": SettingURIEntry(defaultsKey: .enableSwapBar, kind: .boolean, isWritable: true),
        "swapOnThawIconClick": SettingURIEntry(defaultsKey: .swapOnThawIconClick, kind: .boolean, isWritable: true),
        "searchOnThawIconClick": SettingURIEntry(defaultsKey: .searchOnThawIconClick, kind: .boolean, isWritable: true),
        "showAlwaysHiddenOnIconDoubleClick": SettingURIEntry(defaultsKey: .showAlwaysHiddenOnIconDoubleClick, kind: .boolean, isWritable: true),
        "fetchReleaseNotes": SettingURIEntry(defaultsKey: .fetchReleaseNotes, kind: .boolean, isWritable: true),
        "showReleaseNotesAfterUpdate": SettingURIEntry(defaultsKey: .showReleaseNotesAfterUpdate, kind: .boolean, isWritable: true),
        "showSpaceIndicator": SettingURIEntry(defaultsKey: .showSpaceIndicator, kind: .boolean, isWritable: true),
        "enableRecordingWatch": SettingURIEntry(defaultsKey: .enableRecordingWatch, kind: .boolean, isWritable: true),
        "zenModeWhileRecording": SettingURIEntry(defaultsKey: .zenModeWhileRecording, kind: .boolean, isWritable: true),
        "enableDesktopMenuHiding": SettingURIEntry(defaultsKey: .enableDesktopMenuHiding, kind: .boolean, isWritable: true),
    ]) { general, _ in general }

    /// Derived from keyTable so the allow-lists can never disagree with it.
    static var supportedBooleanKeys: [String] {
        keyTable.compactMap { $0.value.isBoolean ? $0.key : nil }.sorted()
    }

    static var doubleKeys: [String] {
        keyTable.compactMap { entry in
            if case .double = entry.value.kind {
                return entry.key
            }
            return nil
        }.sorted()
    }

    static var enumKeys: [String] {
        keyTable.compactMap { entry in
            if case .enumeration = entry.value.kind {
                return entry.key
            }
            return nil
        }.sorted()
    }
}

extension SettingsURIHandler {
    // MARK: - Validation

    /// Accept Ice parameter aliases for script compatibility; output uses current names.
    private static let legacyKeyAliases: [String: String] = [
        "useIceBar": "useThawBar",
        "useIceBarOnlyOnNotchedDisplay": "useThawBarOnlyOnNotchedDisplay",
        "customIceIconIsTemplate": "customThawIconIsTemplate",
        "showIceIcon": "showThawIcon",
        "iceBarLocationOnHotkey": "thawBarLocationOnHotkey",
        "iceBarLocation": "thawBarLocation",
        "iceBarLayout": "thawBarLayout",
    ]

    static func canonicalKey(_ key: String) -> String {
        legacyKeyAliases[key] ?? key
    }

    /// Checks if a settings key is supported for URI manipulation.
    static func isValidSettingsKey(_ key: String) -> Bool {
        let key = canonicalKey(key)
        return keyTable[key] != nil || perDisplayKeys.contains(key)
    }

    /// Unset keys use shipped defaults registered through object(forKey:).
    static func effectiveBool(for entry: SettingURIEntry) -> Bool {
        computedBooleans[entry.defaultsKey]?() ?? (Defaults.object(forKey: entry.defaultsKey) as? Bool) ?? false
    }

    /// Reads a double setting's effective value, with the same registered-default lookup as effectiveBool(for:).
    static func effectiveDouble(for entry: SettingURIEntry) -> Double {
        (Defaults.object(forKey: entry.defaultsKey) as? Double) ?? 0
    }

    static func parseBool(_ value: String) -> Bool? {
        let lowercased = value.lowercased()
        if lowercased == "true" || lowercased == "1" || lowercased == "yes" {
            return true
        } else if lowercased == "false" || lowercased == "0" || lowercased == "no" {
            return false
        }
        return nil
    }

    static func parseDouble(_ value: String) -> Double? {
        return Double(value)
    }

    /// Per-display settings keys, stored in DisplaySettingsManager rather than Defaults.
    static var perDisplayKeys: [String] {
        PerDisplayURIKeys.all.map(\.name)
    }

    // MARK: - Reveal Item Resolution

    /// Require exactly one of bundle or itemID; canonicalize itemID directly.
    /// Reject bundle requests unless the bundleID: prefix matches exactly one assigned identifier.
    static func resolveRevealItemIdentifier(
        bundle: String?,
        itemID: String?,
        sectionAssignment: [String: MenuBarSection.Name]
    ) -> String? {
        resolveRevealItemIdentifier(bundle: bundle, itemID: itemID, candidates: Array(sectionAssignment.keys))
    }

    /// Resolves bundle or item-id against the given item identifiers, such as
    /// the assigned items for a reveal or the held ones for a release.
    static func resolveRevealItemIdentifier(bundle: String?, itemID: String?, candidates: [String]) -> String? {
        let hasBundle = !(bundle?.isEmpty ?? true)
        let hasItemID = !(itemID?.isEmpty ?? true)

        guard hasBundle != hasItemID else {
            diagLog.warning(
                "Settings URI reveal-item: expected exactly one of bundle/item-id, got bundle=\(bundle ?? "nil"), item-id=\(itemID ?? "nil")"
            )
            return nil
        }

        if hasItemID, let itemID {
            return MenuBarItemTag.canonicalPersistentIdentifier(itemID)
        }

        guard let bundle else { return nil }

        let prefix = "\(bundle):"
        let matches = candidates.filter { $0.hasPrefix(prefix) }
        guard let match = matches.first, matches.count == 1 else {
            diagLog.warning(
                "Settings URI reveal-item: bundle '\(bundle)' matched \(matches.count) assigned item(s), expected exactly 1"
            )
            return nil
        }

        return match
    }
}

// MARK: - Notification Names

extension Notification.Name {
    /// Posted when a setting is changed externally via Settings URI scheme.
    static let settingsDidChangeViaURI = Notification.Name("com.stonerl.Thaw.settingsDidChangeViaURI")

    /// Posted when a per-display setting is changed externally via Settings URI scheme.
    static let perDisplaySettingsDidChangeViaURI = Notification.Name("com.stonerl.Thaw.perDisplaySettingsDidChangeViaURI")

    /// Posted when a get request response is broadcast via distributed notification.
    static let settingsURIGetResponse = Notification.Name("com.stonerl.Thaw.settingsURIGetResponse")

    /// Posted when the Settings URI whitelist changes.
    static let settingsURIWhitelistDidChange = Notification.Name("com.stonerl.Thaw.settingsURIWhitelistDidChange")
}

extension SettingsURIHandler.SettingURIEntry {
    /// How a setting's value is stored and parsed.
    enum Kind {
        case boolean
        case double(min: Double, max: Double)
        case integer(min: Int, max: Int)
        /// An integer-backed enum validated by name: RehideStrategy
        /// or SettingsAppearance.
        case enumeration
        case string
    }
}
