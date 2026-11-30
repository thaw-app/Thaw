//
//  MenuBarItemHoverReadouts.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import Observation

/// What hovering over one menu bar item shows. An item switched off gets neither its name nor its
/// details, and an item with details under it gets no name, so the two never overlap.
@MainActor
enum MenuBarItemHoverReadouts {
    /// Who owns the name tooltip in CustomTooltipPanel.
    static let nameTooltipOwner = "menuBar"

    /// The item the details hang under, or nil while none show.
    static var detailsItemWindowID: CGWindowID?

    /// Where the switched-off items are stored. The feature keeps its own key, as GroupFolders does.
    static let switchedOffKey = "MenuBarItemHoverReadoutsOff"

    /// The items switched off, by tag identifier. Every other item is on.
    static func switchedOff() -> Set<String> {
        Set(Defaults.store.stringArray(forKey: switchedOffKey) ?? [])
    }

    static func isOn(for identifier: String) -> Bool {
        !switchedOff().contains(identifier)
    }

    static func setOn(_ isOn: Bool, for identifier: String) {
        var off = switchedOff()
        if isOn {
            off.remove(identifier)
        } else {
            off.insert(identifier)
        }
        Defaults.store.set(off.sorted(), forKey: switchedOffKey)
        MenuBarItemSwitchRevision.shared.bump()
    }

    /// Every item shows on hover again, as Reset All Settings asks.
    static func reset() {
        Defaults.store.removeObject(forKey: switchedOffKey)
        MenuBarItemSwitchRevision.shared.bump()
    }

    /// Whether the name tooltip may show for the item in windowID. identifier is nil for Thaw's own icon.
    static func showsName(identifier: String?, windowID: CGWindowID) -> Bool {
        windowID != detailsItemWindowID && identifier.map(isOn(for:)) ?? true
    }
}

/// Counts writes to an item's own switches, so a toggle holding a copy reads it again when a menu flips it.
@MainActor
@Observable
final class MenuBarItemSwitchRevision {
    static let shared = MenuBarItemSwitchRevision()

    private(set) var value = 0

    func bump() {
        value &+= 1
    }
}
