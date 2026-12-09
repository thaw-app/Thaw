//
//  ControlItemAccessibilityName.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

nonisolated extension ControlItemIdentifier {
    /// What VoiceOver calls the item: the app for the icon, the section for a divider.
    /// Thaw recognizes its own items by the accessibility identifier, never by this name.
    var accessibilityName: String {
        switch self {
        case .visible:
            Constants.displayName
        case .hidden:
            Self.dividerName(MenuBarSectionName.hidden.localizedName)
        case .alwaysHidden:
            Self.dividerName(MenuBarSectionName.alwaysHidden.localizedName)
        }
    }

    private static func dividerName(_ section: String) -> String {
        String(localized: "\(section) section", comment: "VoiceOver name of the menu bar divider that shows or hides a section. The argument is the section's name.")
    }
}
