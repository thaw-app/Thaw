//
//  ShortcutRows.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import SwiftUI
import ThawUI

// MARK: - ShortcutRow

/// A shortcut on the Shortcuts page: one of Thaw's actions, or a menu bar item's or a profile's.
@MainActor
struct ShortcutRow: Identifiable {
    enum Kind {
        case action(HotkeyAction)
        case item(MenuBarItemHotkeyRow)
        case profile(ProfileMetadata)
    }

    let id: String
    let tab: ShortcutsTab
    let kind: Kind
    let hotkey: Hotkey
    /// The name the row shows, which a duplicate's note uses.
    let title: String
    /// What else the filter field finds the row by: an item's app and bundle.
    let otherNames: [String]

    var isItem: Bool {
        if case .item = kind { true } else { false }
    }

    /// The keys the filter field matches, or nil without a shortcut. A stored combination counts even when another
    /// shortcut holds the keys, so a search for them finds both.
    var keys: ShortcutKeys? {
        guard let combination = hotkey.keyCombination else { return nil }
        let label = combination.key.stringValue(spaceName: String(localized: HotkeyRecorderStrings.thaw.spaceKey))
        return ShortcutKeys(modifiers: combination.modifiers, keyNames: combination.key == .space ? [label, "space"] : [label])
    }
}

extension ShortcutRow {
    /// Every shortcut the page lists on these tabs, tab by tab in the page's order.
    static func rows(
        on tabs: [ShortcutsTab],
        settings: HotkeysSettings,
        simpleMode: Bool,
        alwaysHiddenOn: Bool,
        items: [MenuBarItemHotkeyRow],
        profiles: [ProfileMetadata],
        profileHotkeys: [UUID: Hotkey]
    ) -> [ShortcutRow] {
        tabs.flatMap { tab -> [ShortcutRow] in
            var rows = tab.actions(simpleMode: simpleMode, alwaysHiddenOn: alwaysHiddenOn).compactMap { action -> ShortcutRow? in
                guard let hotkey = settings.hotkey(withAction: action), let row = action.settingsRow else { return nil }
                return ShortcutRow(
                    id: "action.\(action.rawValue)",
                    tab: tab,
                    kind: .action(action),
                    hotkey: hotkey,
                    title: String(localized: row.title),
                    otherNames: []
                )
            }
            if tab.listsItems(simpleMode: simpleMode) {
                rows += items.map { item in
                    ShortcutRow(
                        id: "item.\(item.id)",
                        tab: tab,
                        kind: .item(item),
                        hotkey: item.hotkey,
                        title: item.name,
                        otherNames: [item.appName, item.bundle].compactMap(\.self)
                    )
                }
            }
            if tab == .profiles {
                rows += profiles.compactMap { meta in
                    profileHotkeys[meta.id].map { hotkey in
                        ShortcutRow(id: "profile.\(meta.id)", tab: tab, kind: .profile(meta), hotkey: hotkey, title: meta.name, otherNames: [])
                    }
                }
            }
            return rows
        }
    }

    /// The rows the filter field and filter leave, under their tabs in the page's order.
    static func results(_ rows: [ShortcutRow], query: ShortcutQuery, filter: ShortcutFilter) -> [ShortcutGroup] {
        let matching = rows.filter { row in
            filter.includes(isAssigned: row.hotkey.keyCombination != nil)
                && query.matches(names: [row.title] + row.otherNames, keys: row.keys)
        }
        return matching.chunked(on: \.tab).map { ShortcutGroup(tab: $0.0, rows: Array($0.1)) }
    }

    /// The line under each row whose combination another listed row has too, by row.
    static func duplicateNotes(_ rows: [ShortcutRow]) -> [String: String] {
        let shortcuts = rows.map { ShortcutDuplicates.Shortcut(id: $0.id, name: $0.title, combination: $0.hotkey.keyCombination) }
        return ShortcutDuplicates.others(in: shortcuts).mapValues(ShortcutDuplicates.note(naming:))
    }
}

/// One tab's rows among the filtered shortcuts.
@MainActor
struct ShortcutGroup: Identifiable {
    let tab: ShortcutsTab
    let rows: [ShortcutRow]

    var id: ShortcutsTab {
        tab
    }
}

// MARK: - Actions

extension ShortcutsTab {
    /// The built-in shortcuts the tab lists, in order. Simple Mode leaves out the ones its settings search leaves out,
    /// and Always Hidden's is listed while that section is on.
    func actions(simpleMode: Bool, alwaysHiddenOn: Bool) -> [HotkeyAction] {
        let actions: [HotkeyAction] = switch self {
        case .visibility:
            [.toggleHiddenSection, .toggleAlwaysHiddenSection, .toggleSwap, .toggleAutoRehide, .toggleZenMode, .toggleApplicationMenus, .revealSystemMenuBar]
        case .menuBarItems: [.searchMenuBarItems, .showItemHints]
        case .layout: [.toggleLayoutEditor, .toggleLayoutWindow]
        case .thawBar: [.enableThawBar]
        case .profiles: []
        }
        return actions.filter { action in
            guard action != .toggleAlwaysHiddenSection || alwaysHiddenOn, let anchor = action.settingsRow?.anchor else { return false }
            return !simpleMode || !SearchIndex.fullModeOnlyIDs.contains(anchor)
        }
    }

    /// Whether the tab lists a shortcut for each menu bar item. Those are Full Mode's.
    func listsItems(simpleMode: Bool) -> Bool {
        self == .menuBarItems && !simpleMode
    }
}

extension HotkeyAction {
    /// The built-in action's row on the Shortcuts page: its title, which settings search finds it by too, and the id
    /// the search result lands on. Item and profile shortcuts have rows of their own.
    var settingsRow: (title: LocalizedStringResource, anchor: String)? {
        switch self {
        case .toggleHiddenSection: ("Show or hide hidden items", "hotkeys.toggleHiddenSection")
        case .toggleAlwaysHiddenSection: ("Show or hide Always Hidden items", "hotkeys.toggleAlwaysHiddenSection")
        case .toggleSwap: ("Swap shown and hidden items", "hotkeys.toggleSwap")
        case .searchMenuBarItems: ("Search menu bar items", "hotkeys.searchMenuBarItems")
        case .showItemHints: ("Open an item by letter", "hotkeys.showItemHints")
        case .revealSystemMenuBar: ("Reveal the menu bar", "hotkeys.revealSystemMenuBar")
        case .enableThawBar: ("Turn \(Constants.displayName) Bar on or off", "hotkeys.enableThawBar")
        case .toggleApplicationMenus: ("Hide or show app menus", "hotkeys.toggleApplicationMenus")
        case .toggleAutoRehide: ("Turn “Hide items again” on or off", "hotkeys.toggleAutoRehide")
        case .toggleZenMode: ("Toggle Zen Mode", "hotkeys.toggleZenMode")
        case .toggleLayoutEditor: ("Show Layout", "hotkeys.toggleLayoutEditor")
        case .toggleLayoutWindow: ("Show Layout in a window", "hotkeys.toggleLayoutWindow")
        case .profileApply, .openMenuBarItem: nil
        }
    }
}

// MARK: - MenuBarItemHotkeyRow

/// A menu bar item's shortcut, which opens its menu. Shortcuts for items whose app isn't running stay listed, so they
/// can be cleared.
@MainActor
struct MenuBarItemHotkeyRow: Identifiable {
    /// The item's identifier.
    let id: String
    let name: String
    /// The app the item belongs to, when it is running.
    let appName: String?
    let bundle: String
    /// The item on the menu bar, or nil while its app isn't running.
    let item: MenuBarItem?
    let hotkey: Hotkey

    var isRunning: Bool {
        item != nil
    }

    /// The items with a shortcut, by section with the rightmost first, then the ones whose app isn't running by name.
    static func rows(itemManager: MenuBarItemManager, itemHotkeys: [String: Hotkey]) -> [MenuBarItemHotkeyRow] {
        let customNames = MenuBarItemDisplayName.customNames()
        // Reversed so the rightmost item (the clock) comes first.
        var rows = MenuBarSection.Name.allCases
            .flatMap { itemManager.managedItems(for: $0).reversed() }
            .filter { !$0.isControlItem && $0.sourcePID != nil }
            .uniqued(on: \.uniqueIdentifier)
            .compactMap { item -> MenuBarItemHotkeyRow? in
                guard let hotkey = itemHotkeys[item.uniqueIdentifier] else { return nil }
                return MenuBarItemHotkeyRow(
                    id: item.uniqueIdentifier,
                    name: MenuBarItemDisplayName.displayName(for: item, customNames: customNames),
                    appName: MenuBarItemDisplayName.ownerName(for: item),
                    bundle: item.tag.namespace.description,
                    item: item,
                    hotkey: hotkey
                )
            }
        let seen = Set(rows.map(\.id))

        let absent = itemHotkeys
            .filter { id, hotkey in hotkey.keyCombination != nil && !seen.contains(id) }
            .map { (id: $0.key, hotkey: $0.value, name: lastKnownName(for: $0.key, customNames: customNames)) }
            .sorted { lhs, rhs in
                if lhs.name != rhs.name {
                    return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                }
                return lhs.id < rhs.id
            }
        for entry in absent {
            rows.append(MenuBarItemHotkeyRow(
                id: entry.id,
                name: entry.name,
                appName: nil,
                bundle: MenuBarItemTag.persistentIdentifierParts(entry.id)?.namespace ?? entry.id,
                item: nil,
                hotkey: entry.hotkey
            ))
        }
        return rows
    }

    /// Best-effort display name for an absent item: the saved custom name if
    /// present, otherwise the title component of its identifier.
    private static func lastKnownName(for identifier: String, customNames: [String: String]) -> String {
        if let custom = customNames[identifier], !custom.isEmpty {
            return custom
        }
        // identifier is "namespace:title[:index]"; surface the title component.
        let parts = identifier.split(separator: ":")
        if parts.count >= 2 {
            return String(parts[1])
        }
        return identifier
    }
}
