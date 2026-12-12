//
//  SystemShortcuts.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Carbon.HIToolbox
import ThawUI

/// The keyboard shortcuts macOS has turned on for itself, as a snapshot to compare a combination against,
/// with the names System Settings shows for the ones it lists.
nonisolated struct SystemShortcuts: Equatable {
    /// How macOS uses a combination.
    enum Use: Equatable {
        /// A shortcut in System Settings, in its words.
        case named(String)
        /// One System Settings doesn't list, such as ⌘Tab, or one whose name couldn't be read.
        case unnamed
    }

    /// One shortcut in System Settings' list, as macOS ships it.
    struct Entry: Equatable {
        /// The symbolic hotkey identifier, the key of the person's changes in AppleSymbolicHotKeys.
        let id: Int
        let combination: KeyCombination?
        let isEnabled: Bool
        let name: String
    }

    private var enabled = Set<KeyCombination>()
    private var names = [KeyCombination: String]()

    init() {
        // Nothing claimed.
    }

    /// - Parameters:
    ///   - claimed: The system's symbolic hotkeys as CopySymbolicHotKeys lists them. Only this says which are on.
    ///   - entries: System Settings' list, which names them by identifier.
    ///   - changes: The person's changes to that list: the AppleSymbolicHotKeys table, keyed by identifier.
    init(claimed: [Any], entries: [Entry], changes: [String: Any]) {
        enabled = Set(claimed.compactMap(Self.claimedCombination))
        for entry in entries.sorted(by: { $0.id < $1.id }) {
            guard
                let combination = Self.current(entry, changes: changes[String(entry.id)] as? [String: Any]),
                enabled.contains(combination),
                names[combination] == nil
            else {
                continue
            }
            names[combination] = entry.name
        }
    }

    /// What macOS uses the combination for, or nil when it doesn't use it.
    func use(of combination: KeyCombination) -> Use? {
        guard enabled.contains(combination) else { return nil }
        return names[combination].map(Use.named) ?? .unnamed
    }

    // MARK: Reading the lists

    /// System Settings' entries in one of its tables: groups of entries, each with a symbolic hotkey identifier, its
    /// default key and modifiers, and a name to look up. Entries the table only displays carry no identifier and are left out.
    static func entries(fromTable table: Any, name: (String) -> String?) -> [Entry] {
        guard let list = table as? [Any] else { return [] }
        return list.flatMap { element -> [Entry] in
            guard let element = element as? [String: Any] else { return [] }
            if let children = element["elements"] {
                return entries(fromTable: children, name: name)
            }
            // The key is spelled this way in macOS's own tables.
            guard
                let id = element["sybmolichotkey"] as? Int,
                let key = element["name"] as? String,
                let title = name(key.replacing("DO_NOT_LOCALIZE: ", with: ""))
            else {
                return []
            }
            let combination = (element["key"] as? Int).flatMap { keyCode in
                combination(keyCode: keyCode, eventFlags: element["modifier"] as? Int ?? 0)
            }
            let isEnabled = element["enabled"].map(isOn) ?? true
            return [Entry(id: id, combination: combination, isEnabled: isEnabled, name: title)]
        }
    }

    /// The entry's combination with the person's change applied, or nil when it is off or has none.
    /// A change that only turns an entry on or off keeps its default keys.
    private static func current(_ entry: Entry, changes change: [String: Any]?) -> KeyCombination? {
        guard let change else {
            return entry.isEnabled ? entry.combination : nil
        }
        guard change["enabled"].map(isOn) ?? entry.isEnabled else {
            return nil
        }
        guard
            let value = change["value"] as? [String: Any],
            let parameters = value["parameters"] as? [NSNumber],
            parameters.count >= 3
        else {
            return entry.combination
        }
        return combination(keyCode: parameters[1].intValue, eventFlags: parameters[2].intValue)
    }

    private static func claimedCombination(_ element: Any) -> KeyCombination? {
        guard
            let hotkey = element as? [String: Any],
            isOn(hotkey[kHISymbolicHotKeyEnabled]),
            let keyCode = hotkey[kHISymbolicHotKeyCode] as? Int,
            let modifiers = hotkey[kHISymbolicHotKeyModifiers] as? Int
        else {
            return nil
        }
        return combination(keyCode: keyCode, modifiers: Modifiers(carbonFlags: modifiers), function: modifiers & kEventKeyModifierFnMask != 0)
    }

    private static func isOn(_ value: Any?) -> Bool {
        (value as? Bool) ?? (value as? NSNumber)?.boolValue ?? false
    }

    // MARK: Keys and modifiers

    /// A combination from a key code and modifiers in NSEvent's flags, as System Settings' tables and AppleSymbolicHotKeys store them.
    static func combination(keyCode: Int, eventFlags: Int) -> KeyCombination? {
        let flags = NSEvent.ModifierFlags(rawValue: UInt(truncatingIfNeeded: eventFlags))
        return combination(keyCode: keyCode, modifiers: Modifiers(nsEventFlags: flags), function: flags.contains(.function))
    }

    /// The function row, the arrows and the keys beside them report Fn whether or not it is held.
    private static let keysReportingFn: Set<KeyCode> = [
        .f1, .f2, .f3, .f4, .f5, .f6, .f7, .f8, .f9, .f10, .f11, .f12, .f13, .f14, .f15, .f16, .f17, .f18, .f19, .f20,
        .leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end, .pageUp, .pageDown, .forwardDelete, .help,
    ]

    /// Nil for no key, and for Fn held with any other key: a Thaw shortcut can't include Fn, so it can't be the same.
    private static func combination(keyCode: Int, modifiers: Modifiers, function: Bool) -> KeyCombination? {
        let key = KeyCode(rawValue: keyCode)
        guard key.isValid, keyCode != Int(UInt16.max), !function || keysReportingFn.contains(key) else {
            return nil
        }
        return KeyCombination(key: key, modifiers: modifiers)
    }
}
