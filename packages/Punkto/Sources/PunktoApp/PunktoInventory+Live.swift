//
//  PunktoInventory+Live.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit
import ThawAXProvider

/// The read of the running apps and the order file. The rule that picks from them is in PunktoInventory.swift.
extension PunktoInventory {
    /// The apps to offer, left to right as they sit on the bar when the order file can be read.
    static func current(chosen: Set<String>) async -> [HideableApp] {
        let own = Bundle.main.bundleIdentifier
        if PunktoAccessibility.isGranted {
            // Off the main thread, so the panel draws while the bar is read.
            let items = await MenuBarItemAXProvider.menuBarItemsConcurrent(option: [])
            if !items.isEmpty {
                let names = runningAppNames()
                let onBar = apps(
                    from: items,
                    name: { names[$0] ?? name(of: $0) },
                    isOwn: { $0 == own },
                    canHide: { RuntimeSectionController.canAssign($0, to: .hidden, experimentalSystemItemHiding: true) }
                )
                return adding(chosen: chosen, running: running(), to: onBar)
            }
        }
        let store = RuntimePositionStoreAdapter()
        let positions = readablePositions(in: store) ?? [:]
        let owners = ownerResolver()
        let apps = candidates(
            running: running(),
            // An empty table means nothing was learned, not that nothing has an item.
            tableKeys: positions.isEmpty ? nil : Array(positions.keys),
            isListed: controlCenterList(),
            isOwn: { $0 == own }
        )
        let places = barPlaces(
            positions: positions,
            owner: { store.parseStatusKey($0).map { owners($0.owner) } },
            isParked: store.isParkedWeight
        )
        // Apple's own items chosen while the bar could be read keep their rows, so they can be shown again.
        return adding(chosen: chosen, running: running(), to: inBarOrder(apps, places: places))
    }

    /// What an item is chosen by: its app, or the panel's row for one of Apple's own items.
    static func choiceID(of item: MenuBarItem) -> String? {
        let own = Bundle.main.bundleIdentifier
        return PunktoHider.choiceID(of: item, isOwn: { $0 == own })
    }

    /// The panel row of each of Apple's own items on the bar, by its key in the order table.
    static func systemRowsByTableKey() -> [String: String] {
        let store = RuntimePositionStoreAdapter()
        guard PunktoAccessibility.isGranted, let positions = readablePositions(in: store) else { return [:] }
        let own = Bundle.main.bundleIdentifier
        let items = MenuBarItemAXProvider.menuBarItems(option: [])
        let keys = Array(positions.keys)
        var rows = [String: String]()
        for item in items where isSystemRow(item, isOwn: { $0 == own }) {
            guard let key = store.resolveKey(for: item, existingKeys: keys, positions: positions, liveItems: items) else { continue }
            rows[key] = systemRow(of: item)
        }
        return rows
    }

    private static func running() -> [Running] {
        NSWorkspace.shared.runningApplications.filter { !$0.isTerminated }.map {
            Running(
                bundleID: $0.bundleIdentifier,
                name: $0.localizedName,
                isBackgroundOnly: $0.activationPolicy == .prohibited,
                executableName: $0.executableURL?.lastPathComponent
            )
        }
    }

    private static func runningAppNames() -> [String: String] {
        var result = [String: String]()
        for app in NSWorkspace.shared.runningApplications {
            if let bundleID = app.bundleIdentifier, let name = app.localizedName { result[bundleID] = name }
        }
        return result
    }

    /// Some apps register items under their display or executable name. Resolve those owners to bundle IDs.
    static func ownerResolver() -> (String) -> String {
        var byName = [String: String]()
        for app in NSWorkspace.shared.runningApplications {
            guard let bundleID = app.bundleIdentifier else { continue }
            for name in [app.localizedName, app.executableURL?.lastPathComponent].compactMap(\.self) {
                byName[name] = byName[name] ?? bundleID
            }
        }
        return { owner in byName[owner] ?? owner }
    }

    /// Whether Control Center's list of apps knows an app, or nil without access to that list.
    /// It's the same file Native hiding uses.
    static func controlCenterList() -> ((String) -> Bool)? {
        guard PunktoNativeHider.appListAccess.hasAccess else { return nil }
        let store = NativeAppVisibilityStore()
        return { bundleID in (try? store.isAllowed(bundleID: bundleID)) != nil }
    }

    /// Whether the list is narrowed to apps with menu bar items: either record can be read.
    static var listIsNarrowed: Bool {
        readablePositions(in: RuntimePositionStoreAdapter())?.isEmpty == false || PunktoNativeHider.appListAccess.hasAccess
    }

    /// An app's name from its bundle, for a chosen app that isn't running.
    static func name(of bundleID: String) -> String? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        return (FileManager.default.displayName(atPath: url.path) as NSString).deletingPathExtension
    }

    /// A readable table can be empty. Only a lack of access returns nil.
    private static func readablePositions(in store: RuntimePositionStoreAdapter) -> [String: Int]? {
        guard store.positionsDomainIsAccessible() else { return nil }
        return store.currentPositions()
    }
}
