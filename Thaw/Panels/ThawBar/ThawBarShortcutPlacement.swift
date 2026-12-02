//
//  ThawBarShortcutPlacement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// Where a shortcut opens the Thaw Bar. Stored as the thawBarLocationOnHotkey switch,
/// which profiles and thaw:// links also read, so both values keep their meaning.
nonisolated enum ThawBarShortcutPlacement: CaseIterable, Hashable, Identifiable {
    /// The shortcut opens the bar where the display's Location says.
    case location
    /// The shortcut opens the bar centered on the pointer, wherever it is on the screen.
    case pointer

    init(opensAtPointer: Bool) {
        self = opensAtPointer ? .pointer : .location
    }

    var opensAtPointer: Bool {
        self == .pointer
    }

    var id: Self {
        self
    }

    var localized: LocalizedStringKey {
        switch self {
        case .location: "Use Location"
        case .pointer: "Centered on the pointer"
        }
    }
}
