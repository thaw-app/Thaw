//
//  MenuBarItem.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

// MARK: - MenuBarItem (app-only additions)

extension MenuBarItem {
    nonisolated var displayName: String {
        if let custom = customName, !custom.trimmingCharacters(in: .whitespaces).isEmpty {
            return custom
        }
        return nameWithoutCustomName
    }

    /// The item's name with any name the user gave it left out.
    nonisolated var nameWithoutCustomName: String {
        // Thaw's own spacers carry their autosave name as the title; show a
        // human name in the layout editor, search, and menus instead.
        if MenuBarSpacerManager.isSpacerTag(tag) {
            return String(localized: "Spacer")
        }
        if let folder = GroupFolders.label(for: tag) {
            return folder
        }
        if let label = CustomItemSlot.label(for: tag) {
            return label
        }

        return autoDetectedName
    }

    /// Whether the item has a menu or action to launch, rather than being bar
    /// furniture. Used by surfaces that activate items (palette, Shortcuts);
    /// surfaces that arrange the bar keep the bare isControlItem check.
    nonisolated var isUserActionable: Bool {
        !isControlItem
            && !isSystemClone
            && !isTransientControlCenterItem
            && !tag.isNativeOverflowControl
            // Spacers are deliberately not control items so they stay
            // draggable, but there is nothing to launch in one.
            && !(tag.isThawOwnedNamespace
                && tag.title.hasPrefix(MenuBarSpacerManager.autosavePrefix))
            // A folder icon opens a bar.
            && !(tag.isThawOwnedNamespace && tag.title.hasPrefix(GroupFolders.autosavePrefix))
    }

    /// Keyed by uniqueIdentifier, not windowID, which changes across app restarts.
    nonisolated var customName: String? {
        get {
            let names = Defaults.dictionary(forKey: .menuBarItemCustomNames) as? [String: String] ?? [:]
            return names[uniqueIdentifier]
        }
        set {
            var names = Defaults.dictionary(forKey: .menuBarItemCustomNames) as? [String: String] ?? [:]
            if let newValue, !newValue.trimmingCharacters(in: .whitespaces).isEmpty {
                names[uniqueIdentifier] = newValue
            } else {
                names.removeValue(forKey: uniqueIdentifier)
            }
            Defaults.set(names, forKey: .menuBarItemCustomNames)
        }
    }
}
