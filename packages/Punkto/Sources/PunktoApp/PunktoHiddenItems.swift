//
//  PunktoHiddenItems.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// One entry of the Punkto Bar: an item of a hidden app, or under Native the app itself.
nonisolated struct PunktoHiddenItem: Identifiable, Equatable {
    let id: String
    let bundleID: String
    let name: String
    /// The hiding the entry was listed under, which decides how it opens.
    let method: PunktoHidingMethod
    /// The item read from the bar. Native switches the app off, so it has none, and neither has
    /// Full's stand-in when the bar can't be read.
    let item: MenuBarItem?
}

/// What the Punkto Bar lists while Punkto hides apps.
enum PunktoHiddenItems {
    /// Starts the id of a Native entry, which stands for the whole app.
    nonisolated static let appPrefix = "punkto-app:"

    /// Full: each hideable item of a hidden app from the last bar read, or without a read one stand-in
    /// per running app, which can't be opened. Native: one entry per running app; off apps have no item.
    nonisolated static func entries(
        method: PunktoHidingMethod,
        hidden: Set<String>,
        order: [String],
        items: [MenuBarItem]?,
        isRunning: (String) -> Bool,
        name: (String) -> String?,
        bundleID resolve: (MenuBarItem) -> String? = PunktoHider.bundleID(of:)
    ) -> [PunktoHiddenItem] {
        let entries: [PunktoHiddenItem] = switch (method, items) {
        case let (.full, items?):
            items.compactMap { item in
                guard PunktoHider.hidesWithApp(item, bundleID: resolve), let bundleID = resolve(item), hidden.contains(bundleID) else { return nil }
                // One of Apple's own items is named by itself: no app is behind its row.
                let name = bundleID.hasPrefix(PunktoInventory.systemPrefix) ? item.autoDetectedName : name(bundleID) ?? bundleID
                return PunktoHiddenItem(id: item.uniqueIdentifier, bundleID: bundleID, name: name, method: .full, item: item)
            }
        case (.full, nil):
            hidden.filter(isRunning).map {
                PunktoHiddenItem(id: PunktoHider.standInIdentifier(for: $0), bundleID: $0, name: name($0) ?? $0, method: .full, item: nil)
            }
        case (.native, _):
            hidden.filter(isRunning).map {
                PunktoHiddenItem(id: appPrefix + $0, bundleID: $0, name: name($0) ?? $0, method: .native, item: nil)
            }
        }
        let place = { (entry: PunktoHiddenItem) in order.firstIndex(of: entry.bundleID) ?? Int.max }
        return entries.sorted { first, second in
            if place(first) != place(second) { return place(first) < place(second) }
            if first.bundleID != second.bundleID {
                let byName = first.name.localizedStandardCompare(second.name)
                return byName == .orderedSame ? first.bundleID < second.bundleID : byName == .orderedAscending
            }
            return (first.item?.bounds.minX ?? 0) < (second.item?.bounds.minX ?? 0)
        }
    }

    /// The Punkto Bar shows app icons: a picture of the item would need Screen Recording. One of
    /// Apple's own items gets the symbol its panel row has.
    static func icon(for entry: PunktoHiddenItem) -> NSImage? {
        if entry.bundleID.hasPrefix(PunktoInventory.systemPrefix) {
            return NSImage(systemSymbolName: AppIconView.symbol(for: entry.name), accessibilityDescription: entry.name)
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: entry.bundleID) else { return nil }
        return NSWorkspace.shared.icon(forFile: url.path)
    }
}
