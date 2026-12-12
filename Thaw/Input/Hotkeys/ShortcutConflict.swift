//
//  ShortcutConflict.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import ThawUI

/// Why a shortcut won't work, or what else uses its keys. A row shows one at a time, the most pressing first.
///
/// Shortcuts that other apps register can't be listed by macOS, so they are never reported.
nonisolated enum ShortcutConflict: Equatable {
    /// Other Thaw shortcuts have the same keys.
    case thaw([HotkeysSettingsLink.Target])
    /// The app asked for the keys and macOS refused them.
    case refused(KeyCombination)
    /// macOS has a shortcut of its own on these keys turned on, named in System Settings' words when known.
    case macOS(String?)
    /// The keys are a standard menu shortcut that every app has.
    case standard(StandardShortcut)
}

/// What a combination is checked against: Thaw's shortcuts and a snapshot of macOS's.
nonisolated struct ShortcutConflicts {
    /// Every Thaw shortcut that has keys.
    var thaw: [HotkeysSettingsLink.Target: KeyCombination]
    var system: SystemShortcuts

    /// - Parameters:
    ///   - combination: The keys a row holds; nil has nothing to report.
    ///   - target: The row's own shortcut, which doesn't clash with itself. Nil when it isn't one of Thaw's yet.
    ///   - typing: What the key types on the current layout, which is how menus match their shortcuts. Read only
    ///     when a standard shortcut has the same modifiers, since reading it asks the keyboard layout.
    ///   - isRefused: Whether macOS refused the keys when the app asked for them.
    func conflict(
        for combination: KeyCombination?,
        of target: HotkeysSettingsLink.Target?,
        typing: @autoclosure () -> String,
        isRefused: Bool
    ) -> ShortcutConflict? {
        guard let combination else { return nil }
        let others = thaw.filter { $0.key != target && $0.value == combination }.keys
        if !others.isEmpty {
            return .thaw(others.sorted { ($0.kind.rawValue, $0.id) < ($1.kind.rawValue, $1.id) })
        }
        if isRefused {
            return .refused(combination)
        }
        let standard = StandardShortcut.matching(typing: typing(), modifiers: combination.modifiers)
        switch system.use(of: combination) {
        case let .named(name):
            return .macOS(name)
        case .unnamed:
            return standard.map(ShortcutConflict.standard) ?? .macOS(nil)
        case nil:
            return standard.map(ShortcutConflict.standard)
        }
    }
}

/// A shortcut the standard menus give every Mac app. A Thaw shortcut on one takes it from all of them.
nonisolated struct StandardShortcut: Equatable {
    /// What the key types on the current layout.
    let typing: String
    let modifiers: Modifiers
    /// The menu item's name.
    let title: LocalizedStringResource
    /// In the Apple menu, which belongs to macOS rather than to the app.
    let isMacOS: Bool

    private init(_ typing: String, _ modifiers: Modifiers, _ title: LocalizedStringResource, isMacOS: Bool = false) {
        self.typing = typing
        self.modifiers = modifiers
        self.title = title
        self.isMacOS = isMacOS
    }

    // Keyed apart from Thaw's own buttons of the same name, which translate differently.
    static let all = [
        StandardShortcut("q", .command, LocalizedStringResource("Quit (menu command)", defaultValue: "Quit", comment: "A command every Mac app has in its menus.")),
        StandardShortcut("h", .command, LocalizedStringResource("Hide (menu command)", defaultValue: "Hide", comment: "A command every Mac app has in its menus.")),
        StandardShortcut("h", [.option, .command], LocalizedStringResource("Hide Others (menu command)", defaultValue: "Hide Others", comment: "A command every Mac app has in its menus.")),
        StandardShortcut(",", .command, LocalizedStringResource("Settings… (menu command)", defaultValue: "Settings…", comment: "A command every Mac app has in its menus.")),
        StandardShortcut("w", .command, LocalizedStringResource("Close (menu command)", defaultValue: "Close", comment: "A command every Mac app has in its menus.")),
        StandardShortcut("m", .command, LocalizedStringResource("Minimize (menu command)", defaultValue: "Minimize", comment: "A command every Mac app has in its menus.")),
        StandardShortcut("z", .command, LocalizedStringResource("Undo (menu command)", defaultValue: "Undo", comment: "A command every Mac app has in its menus.")),
        StandardShortcut("z", [.shift, .command], LocalizedStringResource("Redo (menu command)", defaultValue: "Redo", comment: "A command every Mac app has in its menus.")),
        StandardShortcut("x", .command, LocalizedStringResource("Cut (menu command)", defaultValue: "Cut", comment: "A command every Mac app has in its menus.")),
        StandardShortcut("c", .command, LocalizedStringResource("Copy (menu command)", defaultValue: "Copy", comment: "A command every Mac app has in its menus.")),
        StandardShortcut("v", .command, LocalizedStringResource("Paste (menu command)", defaultValue: "Paste", comment: "A command every Mac app has in its menus.")),
        StandardShortcut("a", .command, LocalizedStringResource("Select All (menu command)", defaultValue: "Select All", comment: "A command every Mac app has in its menus.")),
        StandardShortcut("q", [.control, .command], LocalizedStringResource("Lock Screen (menu command)", defaultValue: "Lock Screen", comment: "A command in the Apple menu."), isMacOS: true),
        StandardShortcut("q", [.shift, .command], LocalizedStringResource("Log Out (menu command)", defaultValue: "Log Out", comment: "A command in the Apple menu."), isMacOS: true),
    ]

    /// Matched by the character the key types, as menus match it, so it holds on any layout.
    static func matching(typing: @autoclosure () -> String, modifiers: Modifiers) -> StandardShortcut? {
        let candidates = all.filter { $0.modifiers == modifiers }
        guard !candidates.isEmpty else { return nil }
        let typed = typing().lowercased()
        return candidates.first { $0.typing == typed }
    }
}
