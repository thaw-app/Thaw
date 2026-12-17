//
//  PunktoInventory.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import PlatformRuntimeKit

/// Which apps Punkto offers to hide. It never reads the menu bar, so it works from the running
/// apps, narrowed by the menu bar's order file when the user has given Punkto that file.
enum PunktoInventory {
    /// Starts the identifier of a row for one of Apple's own items. What follows is the item's key in
    /// the menu bar's order file, which is what ordering needs.
    nonisolated static let systemPrefix = "system:"

    struct Running {
        let bundleID: String?
        let name: String?
        let isBackgroundOnly: Bool
        /// The executable's name, which some apps register their items under.
        var executableName: String?
    }

    /// The apps with a hideable item on the bar, left to right, from an Accessibility read. Punkto,
    /// Apple's apps, and Thaw with its helpers and modules are never offered.
    nonisolated static func apps(
        from items: [MenuBarItem],
        name: (String) -> String?,
        isOwn: (String) -> Bool,
        canHide: (MenuBarItem) -> Bool = PunktoHider.canHide,
        bundleID resolve: (MenuBarItem) -> String? = PunktoHider.bundleID(of:)
    ) -> [HideableApp] {
        var leftmost = [String: CGFloat]()
        var systemRows = [String: (name: String, x: CGFloat, isLocked: Bool)]()
        for item in items where item.bounds.width > 0 {
            if isSystemRow(item, isOwn: isOwn) {
                systemRows[systemRow(of: item)] = (item.autoDetectedName, item.bounds.minX, !canHide(item))
                continue
            }
            guard PunktoHider.hidesWithApp(item, bundleID: resolve) else { continue }
            guard let bundleID = resolve(item),
                  !isOwn(bundleID), !isWithheldAppleApp(bundleID),
                  !PunktoSettings.thawBundleIDs.contains(where: { ThawMenuBarIdentity.isFamily(bundleID, of: $0) })
            else { continue }
            leftmost[bundleID] = min(leftmost[bundleID] ?? item.bounds.minX, item.bounds.minX)
        }
        let apps = leftmost.map { (id: $0.key, name: name($0.key) ?? $0.key, x: $0.value, isLocked: false) }
        let system = systemRows.map { (id: $0.key, name: $0.value.name, x: $0.value.x, isLocked: $0.value.isLocked) }
        return (apps + system)
            .sorted { ($0.x, $0.id) < ($1.x, $1.id) }
            .map { HideableApp(bundleID: $0.id, name: $0.name, isLocked: $0.isLocked) }
    }

    /// Apple's apps aren't offered, except the one behind the System & App Protection Override
    /// indicator, which Native hiding switches off with a record the kit adds.
    nonisolated static func isWithheldAppleApp(_ bundleID: String) -> Bool {
        SharedConstants.isAppleBundleIdentifier(bundleID) && !NativeAppVisibilityStore.recordAddedBundleIDs.contains(bundleID)
    }

    /// Whether an item is one of Apple's own that the panel lists: Wi-Fi, Bluetooth, the Clock and
    /// the rest. Thaw's and Punkto's own items, and the transient ones macOS shows briefly, are not.
    /// The row of one of Apple's own items. It keeps the item's own identifier, so a choice made
    /// before Menu Bar Layout Access is granted still names the item after.
    nonisolated static func systemRow(of item: MenuBarItem) -> String {
        systemPrefix + item.canonicalIdentifier
    }

    nonisolated static func isSystemRow(_ item: MenuBarItem, isOwn: (String) -> Bool) -> Bool {
        guard item.tag.isSystemItem, item.sectionManagementPolicy.isVisibleInLayout,
              item.tag.namespace != .thaw, !item.isControlItem, !item.isSystemClone, !item.isNativeOverflowControl
        else { return false }
        // MenuBarAgent also draws apps' items it can't attribute by name, so a title that isn't an Apple
        // module, on an item an app is behind, is that app's item.
        if PunktoHider.isAgentDrawnForApp(item), item.sourceApplication != nil {
            return false
        }
        return !(item.tag.namespace.bundleIdentifier.map(isOwn) ?? false)
    }

    /// The apps to offer without a bar read: those in the order file's keys or Control Center's list
    /// (the one System Settings > Menu Bar shows), or every running app when neither can be read.
    nonisolated static func candidates(
        running: [Running],
        tableKeys: [String]?,
        isListed: ((String) -> Bool)? = nil,
        isOwn: (String) -> Bool
    ) -> [HideableApp] {
        var names = [String: String]()
        for app in running {
            guard let bundleID = app.bundleID, !app.isBackgroundOnly,
                  !isOwn(bundleID), !isWithheldAppleApp(bundleID),
                  !PunktoSettings.thawBundleIDs.contains(where: { ThawMenuBarIdentity.isFamily(bundleID, of: $0) })
            else { continue }
            // A key names its app by bundle ID, or for some apps by display or executable name.
            let owners = [bundleID] + [app.name, app.executableName].compactMap(\.self)
            let inTable = tableKeys.map { keys in keys.contains { key in owners.contains { key.hasPrefix("status:\($0)::") } } }
            let evidence = [inTable, isListed.map { $0(bundleID) }].compactMap(\.self)
            if !evidence.isEmpty, !evidence.contains(true) {
                continue
            }
            if names[bundleID] == nil || names[bundleID] == bundleID {
                names[bundleID] = app.name ?? bundleID
            }
        }
        return names
            .map { HideableApp(bundleID: $0.key, name: $0.value) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Adds chosen apps that run but are missing from a bar read, so the user can show them again.
    /// Chosen ones of Apple's own items too: macOS takes some off the bar while they're hidden.
    nonisolated static func adding(chosen: Set<String>, running: [Running], to apps: [HideableApp]) -> [HideableApp] {
        var listed = Set(apps.map(\.bundleID))
        var result = apps
        for app in running {
            guard let bundleID = app.bundleID, chosen.contains(bundleID), !listed.contains(bundleID) else { continue }
            listed.insert(bundleID)
            result.append(HideableApp(bundleID: bundleID, name: app.name ?? bundleID))
        }
        for id in chosen.sorted() where id.hasPrefix(systemPrefix) && !listed.contains(id) {
            result.append(HideableApp(bundleID: id, name: systemName(forRow: id)))
        }
        return result
    }

    /// The name of one of Apple's own items, from its row's id alone.
    nonisolated static func systemName(forRow id: String) -> String {
        let parts = id.dropFirst(systemPrefix.count).split(separator: ":").map(String.init)
        let known = parts.lazy.compactMap(SystemMenuBarModuleCatalog.moduleName(matching:)).first
        return MenuBarItem.titleCased(known ?? parts.last ?? id)
    }

    /// Each app's place from the left, from the order file, whose weights measure distance from the
    /// trailing edge (Clock at 0). An app sits at its leftmost item; parked items don't count.
    nonisolated static func barPlaces(
        positions: [String: Int],
        owner: (String) -> String?,
        isParked: (Int) -> Bool
    ) -> [String: Int] {
        var leftmost = [String: Int]()
        for (key, weight) in positions where !isParked(weight) {
            guard let app = owner(key) else { continue }
            let fromLeft = -weight
            leftmost[app] = min(leftmost[app] ?? fromLeft, fromLeft)
        }
        let ordered = leftmost.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.map(\.key)
        return Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1, $0) })
    }

    /// The apps left to right as they sit on the bar. Apps the order file doesn't place follow,
    /// in the order they came.
    nonisolated static func inBarOrder(_ apps: [HideableApp], places: [String: Int]) -> [HideableApp] {
        apps.enumerated().sorted { first, second in
            switch (places[first.element.bundleID], places[second.element.bundleID]) {
            case let (left?, right?): left < right
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil): first.offset < second.offset
            }
        }
        .map(\.element)
    }
}
