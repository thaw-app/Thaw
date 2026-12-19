//
//  SystemShortcuts+Live.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Carbon.HIToolbox
import Foundation

extension SystemShortcuts {
    /// The snapshot taken in the last second, or a new one. Asking macOS takes a few milliseconds, and a page asks
    /// once for every shortcut row it draws.
    @MainActor
    static func recent() -> SystemShortcuts {
        RecentSystemShortcuts.live.read()
    }
}

/// Keeps a reading of macOS's shortcuts for a second, so the rows a page draws together share one.
@MainActor
final class RecentSystemShortcuts {
    static let live = RecentSystemShortcuts { SystemShortcuts.current() }

    private let take: () -> SystemShortcuts
    private var last: (shortcuts: SystemShortcuts, taken: ContinuousClock.Instant)?

    init(take: @escaping () -> SystemShortcuts) {
        self.take = take
    }

    func read(now: ContinuousClock.Instant = .now) -> SystemShortcuts {
        if let last, now - last.taken < .seconds(1) {
            return last.shortcuts
        }
        let shortcuts = take()
        last = (shortcuts, now)
        return shortcuts
    }
}

nonisolated extension SystemShortcuts {
    /// What macOS has turned on now. Shortcuts that other apps register can't be read, so they are not in it.
    static func current() -> SystemShortcuts {
        SystemShortcuts(claimed: claimedNow(), entries: settingsEntries, changes: changesNow())
    }

    /// The public Carbon list of the system's symbolic hotkeys, defaults included, each with whether it is on.
    private static func claimedNow() -> [Any] {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr else { return [] }
        return list?.takeRetainedValue() as? [Any] ?? []
    }

    /// The person's changes in System Settings, keyed by symbolic hotkey identifier. A shortcut left as macOS
    /// ships it has no entry here.
    private static func changesNow() -> [String: Any] {
        let applicationID = "com.apple.symbolichotkeys" as CFString
        CFPreferencesAppSynchronize(applicationID)
        return CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, applicationID) as? [String: Any] ?? [:]
    }

    /// The Keyboard Shortcuts page reads its list and names from these tables in its own bundle. They are not a
    /// documented interface: if macOS moves them, the shortcuts are still found but go unnamed.
    private static let keyboardSettings = URL(fileURLWithPath: "/System/Library/ExtensionKit/Extensions/KeyboardSettings.appex")

    /// Read once, since the system's own files don't change while Thaw runs.
    private static let settingsEntries = entries(inKeyboardSettings: Bundle(url: keyboardSettings))

    /// The entries of the bundle's tables, named in the language the bundle offers closest to Thaw's.
    static func entries(inKeyboardSettings bundle: Bundle?) -> [Entry] {
        guard let bundle else { return [] }
        let missing = "\u{0}"
        let name: (String) -> String? = { key in
            let text = bundle.localizedString(forKey: key, value: missing, table: "DefaultShortcutsTable")
            return text == missing ? nil : text
        }
        return ["DefaultShortcutsTable", "DefaultSpacesShortcuts"].flatMap { table -> [Entry] in
            guard
                let url = bundle.url(forResource: table, withExtension: "xml"),
                let data = try? Data(contentsOf: url),
                let list = try? PropertyListSerialization.propertyList(from: data, format: nil)
            else {
                return []
            }
            return entries(fromTable: list, name: name)
        }
    }
}
