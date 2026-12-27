//
//  IconPaneTarget.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// A row the keyboard can be on.
nonisolated enum IconPaneTarget: Hashable {
    case app(String)
    /// An app's row in the sidebar's Needs Attention card, which only opens the app's item.
    case attention(String)
    /// A section's show and hide toggle: a row under the icon, the switch on the section's card in the sidebar.
    case section(MenuBarSectionName)
    /// A sidebar card's header, which folds the card or opens it.
    case card(IconPaneCard)
    case search
    /// The switch that shows the swap bar, under the icon. The sidebar has the swap and Zen Mode in its place.
    case swapBar
    case swap
    case zenMode
    case profiles
    case whatsNew
    case settings
    case checkForUpdates
    case support
    case quit
    case profile(UUID)
    case back
    /// The buttons in the sidebar's bar beside Settings: the list switch, More and the pin.
    case layoutSwitch
    case more
    case pin
    /// The buttons in their place while apps are selected: one for each section the selection can go to, then one
    /// that clears it.
    case destination(MenuBarSectionName)
    case deselectAll

    /// The rows that always run the same command.
    private static let commands: [Self: IconPaneCommand] = [
        .search: .search,
        .swap: .toggleSwap,
        .zenMode: .toggleZenMode,
        .whatsNew: .whatsNew,
        .settings: .settings,
        .checkForUpdates: .checkForUpdates,
        .support: .support,
        .more: .more,
    ]

    /// The names of the rows whose name never changes, as the rows show them.
    private static var fixedNames: [Self: String] {
        [
            .search: String(localized: "Search Items…"),
            .swapBar: String(localized: "Show Swap Bar"),
            .swap: String(localized: "Swap Shown and Hidden Items"),
            .zenMode: String(localized: "Zen Mode"),
            .profiles: String(localized: "Profiles"),
            .whatsNew: String(localized: "What’s New…"),
            .settings: String(localized: "Settings…"),
            .checkForUpdates: String(localized: "Check for Updates…"),
            .support: String(localized: "Support \(Constants.displayName)…"),
            .back: String(localized: "Back"),
            // As Layout's library names the same moves.
            .destination(.visible): String(localized: "Show"),
            .destination(.hidden): String(localized: "Hide"),
            .destination(.alwaysHidden): String(localized: "Move to Always Hidden"),
            .deselectAll: String(localized: "Deselect All", comment: "The button in the Thaw icon's sidebar that clears the selection of apps."),
        ]
    }

    var fixedCommand: IconPaneCommand? {
        Self.commands[self]
    }

    var fixedName: String? {
        Self.fixedNames[self]
    }
}
