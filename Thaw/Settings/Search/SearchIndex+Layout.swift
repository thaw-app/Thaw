//
//  SearchIndex+Layout.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

nonisolated extension SearchIndex {
    // MARK: Layout Settings

    static let layoutEntries: [SearchEntry] = [
        SearchEntry(
            id: "layout.showAllSectionsOnUserDrag",
            title: "Show every section while dragging",
            descriptionText: String(localized: "While you ⌘-drag an item, hidden sections open so you can drop it into any of them."),
            pane: .menuBarLayout,
            section: "Sections",
            keywords: String(
                localized: "drag, command, sections, drop, move",
                comment: "Words that find the Show every section while dragging setting in Settings search, separated by commas."
            ).searchTerms,
            property: .layout("showAllSectionsOnUserDrag")
        ),
        SearchEntry(
            id: "layout.captureHiddenItemsAutomatically",
            title: "Capture hidden items automatically",
            descriptionText: String(localized: "Take the pictures your hidden items are missing while you’re away from your Mac."),
            pane: .menuBarLayout,
            section: "Sections",
            keywords: String(
                localized: "capture, automatic, screenshot, picture, images, hidden, always hidden, icons, app icon, color",
                comment: "Words that find the Capture hidden items automatically setting in Settings search, separated by commas."
            ).searchTerms,
            property: .layout("captureHiddenItemsAutomatically")
        ),
        SearchEntry(
            id: "advanced.enableAlwaysHiddenSection",
            title: "Always Hidden",
            descriptionText: String(localized: "Adds a third section for items you rarely need. They stay out of sight when you show your Hidden items."),
            pane: .menuBarLayout,
            section: "Sections",
            keywords: String(
                localized: "always hidden, always-hidden, section, enable, enable the always-hidden section",
                comment: "Words that find the Always Hidden setting in Settings search, separated by commas."
            ).searchTerms,
            property: .layout("enableAlwaysHiddenSection")
        ),
        SearchEntry(
            id: "advanced.sectionDividerStyle",
            title: "Section divider style",
            descriptionText: nil,
            pane: .menuBarLayout,
            section: "Sections",
            keywords: String(
                localized: "divider, style, chevron, line, dot, slash, custom, image, separator, section",
                comment: "Words that find the Section divider style setting in Settings search, separated by commas."
            ).searchTerms,
            property: .layout("sectionDividerStyle")
        ),
        SearchEntry(
            id: "layout.spacers",
            title: "Spacers",
            descriptionText: String(localized: "Insert empty gap items into the menu bar and adjust their width."),
            pane: .menuBarLayout,
            section: "Spacers",
            keywords: String(
                localized: "spacer, gap, space, separator, width",
                comment: "Words that find the Spacers setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "layout.yourItems",
            title: "Your items",
            descriptionText: String(localized: "Make menu bar items of your own that open apps, files, links or Shortcuts."),
            pane: .menuBarLayout,
            section: "Your items",
            keywords: String(
                localized: "item, custom, launcher, app, file, folder, link, shortcut, menu",
                comment: "Words that find the Your items setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "layout.yourItemsPanel",
            title: "Panel",
            descriptionText: String(localized: "Shows all your items in one panel under the menu bar."),
            pane: .menuBarLayout,
            section: "Your items",
            keywords: String(
                localized: "panel, item, custom, launcher, group, app, file, link, shortcut",
                comment: "Words that find the Your Items panel in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "layout.leadingBar",
            title: "Show hidden items on the left",
            descriptionText: String(localized: "Keeps your Hidden items in the menu bar after the front app’s menus."),
            pane: .menuBarLayout,
            section: "After the app’s menus",
            keywords: String(
                localized: "left, hidden, always, row, thaw bar, icons, menu",
                comment: "Words that find the Show hidden items on the left setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "layout.resetMenuBarLayout",
            title: "Reset menu bar layout",
            descriptionText: String(localized: "Moves every movable item except the \(Constants.displayName) icon to the selected section, just like a fresh install."),
            pane: .menuBarLayout,
            keywords: String(
                localized: "reset, layout, fresh, visible, hidden, arrange",
                comment: "Words that find the Reset menu bar layout setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
    ]
}
