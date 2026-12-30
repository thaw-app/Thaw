//
//  IconPaneFilter.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Ifrit
import MenuBarModel

/// Typing in the pane filters its apps by name, matched as Search matches items.
enum IconPaneFilter {
    private static let fuse = PaletteCandidate.matcher()

    /// The apps with an item whose name, original name, its app's name or its identifier matches query, in the pane's
    /// order. All of them without a query.
    static func apps(matching query: String, in content: IconPaneContent) -> [IconPaneApp] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return content.apps }
        return content.apps.filter { app in
            let candidates = app.itemIDs.map { id in
                let names = content.itemNames[id]
                return PaletteCandidate(
                    item: app.item,
                    displayName: names?.displayName ?? app.name,
                    ownerName: names?.ownerName ?? "",
                    identityKey: id,
                    originalName: names?.originalName ?? ""
                )
            }
            return !PaletteCandidate.ranked(matching: query, in: candidates, using: fuse).isEmpty
        }
    }

    /// The query after a key, or nil when the key isn't typing. What a key types adds to it, Delete takes the last
    /// character off, and Space adds a space once something is typed. Escape clears it before doing anything else.
    nonisolated static func edit(_ query: String, keyCode: UInt16, characters: String?, modifiers: NSEvent.ModifierFlags) -> String? {
        guard modifiers.isDisjoint(with: [.command, .control]) else { return nil }
        switch keyCode {
        case 51:
            return query.isEmpty ? nil : String(query.dropLast())
        case 53:
            return query.isEmpty ? nil : ""
        case 49:
            return query.isEmpty ? nil : query + " "
        default:
            // Return, Tab and the like are control characters; arrows and function keys are in the private use area.
            let typed = (characters ?? "").unicodeScalars.filter { scalar in
                !CharacterSet.controlCharacters.contains(scalar) && !(0xF700 ... 0xF8FF).contains(scalar.value)
            }
            return typed.isEmpty ? nil : query + String(String.UnicodeScalarView(typed))
        }
    }
}
