//
//  ThawBarReason.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Why a reveal shows hidden items in the Thaw Bar instead of in the menu bar.
nonisolated enum ThawBarReason: String, Codable, CaseIterable, Sendable {
    /// The display's Thaw Bar setting, or its Always Hidden one.
    case setting
    /// macOS has items behind its own overflow control on the display.
    case systemOverflow
    /// Items didn't fit beside the notch, so Thaw took some off the menu bar.
    case notchOverflow
    /// The items to reveal are wider than the room left in the menu bar.
    case itemsDontFit

    /// Whether the Thaw Bar opens although the display's setting would reveal inline.
    var isFallback: Bool {
        self != .setting
    }

    /// Why the Thaw Bar is used, or nil to reveal inline. itemsOverflowInline takes a capacity
    /// snapshot, so it runs only when nothing before it decides.
    static func resolve(
        settingIsOn: Bool,
        isSystemOverflowActive: Bool,
        notchPushedItemsOut: Bool,
        itemsOverflowInline: () -> Bool = { false }
    ) -> ThawBarReason? {
        if settingIsOn {
            return .setting
        }
        if isSystemOverflowActive {
            return .systemOverflow
        }
        if notchPushedItemsOut {
            return .notchOverflow
        }
        return itemsOverflowInline() ? .itemsDontFit : nil
    }
}
