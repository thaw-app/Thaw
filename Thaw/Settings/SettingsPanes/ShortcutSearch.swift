//
//  ShortcutSearch.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import ThawUI

/// The keys of a shortcut, as the Shortcuts page's filter field matches them.
nonisolated struct ShortcutKeys: Equatable {
    var modifiers: Modifiers
    /// What the key is called: its label as the recorder shows it, and a word for it where the label is a symbol or
    /// is translated.
    var keyNames: [String]
}

/// What the Shortcuts page's filter field asks for. A row matches when each word is in one of its names, or when the
/// query spells keys of its shortcut, in symbols ("⌥S") or in words ("option s", "opt s").
nonisolated struct ShortcutQuery {
    private let words: [String]
    /// The keys the query spells. It needs a modifier, as every shortcut has one, and at most one other word, the key.
    private let spelled: (modifiers: Modifiers, key: String?)?

    init(_ text: String) {
        let lowered = text.lowercased()
        words = lowered.split(whereSeparator: \.isWhitespace).map(String.init)
        spelled = Self.spelledKeys(in: lowered)
    }

    var isEmpty: Bool {
        words.isEmpty
    }

    /// Whether a row with these names, and keys if it has a shortcut, answers the query. An empty query takes every row.
    /// The keys are read only when the names don't answer, since naming a key reads the keyboard layout.
    func matches(names: [String], keys: @autoclosure () -> ShortcutKeys?) -> Bool {
        guard !isEmpty else { return true }
        let namesMatch = words.allSatisfy { word in
            names.contains { $0.range(of: word, options: Self.folding) != nil }
        }
        if namesMatch {
            return true
        }
        guard let spelled, let keys = keys(), keys.modifiers.isSuperset(of: spelled.modifiers) else { return false }
        guard let key = spelled.key else { return true }
        return keys.keyNames.contains { $0.compare(key, options: Self.folding) == .orderedSame }
    }

    private static let folding: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]

    private static let modifierWords: [String: Modifiers] = [
        "command": .command, "cmd": .command,
        "option": .option, "opt": .option, "alt": .option,
        "control": .control, "ctrl": .control, "ctl": .control,
        "shift": .shift,
    ]

    private static let modifierSymbols: [Character: Modifiers] = [
        "⌘": .command, "⌥": .option, "⌃": .control, "⇧": .shift,
    ]

    private static func spelledKeys(in text: String) -> (modifiers: Modifiers, key: String?)? {
        var modifiers = Modifiers()
        var keys = [String]()
        for token in tokens(in: text) {
            if let modifier = modifierWords[token] {
                modifiers.insert(modifier)
                continue
            }
            // Symbols run into the key, as the recorder writes them: "⌥⇧S".
            var rest = ""
            for character in token {
                if let modifier = modifierSymbols[character] {
                    modifiers.insert(modifier)
                } else {
                    rest.append(character)
                }
            }
            if !rest.isEmpty {
                keys.append(rest)
            }
        }
        guard !modifiers.isEmpty, keys.count <= 1 else { return nil }
        return (modifiers, keys.first)
    }

    /// Words split at spaces and plus signs, and at the hyphen of "cmd-s", where a minus key can't be meant.
    private static func tokens(in text: String) -> [String] {
        text.split { $0.isWhitespace || $0 == "+" }.flatMap { token -> [String] in
            let parts = token.split(separator: "-", omittingEmptySubsequences: false).map(String.init)
            guard parts.count > 1, parts.last?.isEmpty == false, parts.dropLast().allSatisfy({ modifierWords[$0] != nil }) else {
                return [String(token)]
            }
            return parts
        }
    }
}

/// Which shortcuts the Shortcuts page lists while it filters.
nonisolated enum ShortcutFilter: CaseIterable, Hashable {
    case all
    case assigned
    case unassigned

    func includes(isAssigned: Bool) -> Bool {
        switch self {
        case .all: true
        case .assigned: isAssigned
        case .unassigned: !isAssigned
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .all: "All"
        case .assigned: "Assigned"
        case .unassigned: "Unassigned"
        }
    }
}

/// Thaw's own shortcuts that share a combination.
nonisolated enum ShortcutDuplicates {
    struct Shortcut<ID: Hashable> {
        let id: ID
        let name: String
        let combination: KeyCombination?
    }

    /// For each shortcut whose combination another one has too, the others' names, in the order given.
    static func others<ID: Hashable>(in shortcuts: [Shortcut<ID>]) -> [ID: [String]] {
        let assigned = shortcuts.filter { $0.combination != nil }
        var others = [ID: [String]]()
        for group in Dictionary(grouping: assigned, by: \.combination).values where group.count > 1 {
            for shortcut in group {
                others[shortcut.id] = group.filter { $0.id != shortcut.id }.map(\.name)
            }
        }
        return others
    }

    /// The line under a row whose keys the named shortcuts use too.
    static func note(naming others: [String]) -> String {
        String(
            localized: "Also used by \(others.formatted(.list(type: .and)))",
            comment: "Under a shortcut on the Shortcuts page whose keys other Thaw shortcuts use too; names them"
        )
    }
}
