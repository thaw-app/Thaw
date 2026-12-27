//
//  SearchIndex+Displays.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

nonisolated extension SearchIndex {
    // MARK: Display Settings

    /// Display settings are configuration-based (per-display and global
    /// templates on DisplaySettingsManager), not direct @Published toggles,
    /// so they are not covered by the drift guard. They are indexed for search
    /// discoverability.
    static let displayEntries: [SearchEntry] = [
        SearchEntry(
            id: "displays.alwaysShowHiddenItems",
            title: "Always show hidden items",
            descriptionText: String(localized: "Hidden items stay in the menu bar instead of waiting for you to reveal them. Has no effect while the \(Constants.displayName) Bar is on."),
            pane: .thawBar,
            keywords: String(
                localized: "always, show, hidden, visible, always shown, menu bar, inline",
                comment: "Words that find the Always show hidden items setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "displays.useThawBarForAlwaysHidden",
            title: "Open Always Hidden in the \(Constants.displayName) Bar",
            descriptionText: String(localized: "Hidden items still show in the menu bar. Showing Always Hidden there would open Hidden too."),
            pane: .thawBar,
            keywords: String(
                localized: "always hidden, ice bar, thaw bar, only, section",
                comment: "Words that find the Open Always Hidden in the Thaw Bar setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "displays.thawBarLocation",
            titleKey: "Location",
            titleText: "\(Constants.displayName) Bar location",
            descriptionText: String(localized: "Where the \(Constants.displayName) Bar opens: under the pointer, under the \(Constants.displayName) icon, or at the left or right edge of the display."),
            pane: .thawBar,
            sectionKey: nil,
            sectionText: nil,
            keywords: String(
                localized: "ice bar, thaw bar, location, mouse, pointer, aligned, edge, dynamic, icon",
                comment: "Words that find the Thaw Bar location setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "displays.thawBarLayout",
            titleKey: "Arrangement",
            titleText: "\(Constants.displayName) Bar arrangement",
            descriptionText: String(localized: "Items are arranged in a row, a column, a grid, separate pieces, or a list with names."),
            pane: .thawBar,
            sectionKey: nil,
            sectionText: nil,
            keywords: String(
                localized: "ice bar, thaw bar, layout, arrangement, horizontal, vertical, grid, columns, split, pieces, list",
                comment: "Words that find the Thaw Bar arrangement setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "displays.thawBarItemSize",
            titleKey: "Item size",
            titleText: "\(Constants.displayName) Bar item size",
            descriptionText: String(localized: "How large items are in the \(Constants.displayName) Bar. At 100% they match the menu bar; smaller sizes fit more items in a row."),
            pane: .thawBar,
            sectionKey: nil,
            sectionText: nil,
            keywords: String(
                localized: "ice bar, thaw bar, item size, icon size, scale, smaller, compact, zoom",
                comment: "Words that find the Thaw Bar item size setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "displays.thawBarShowsItemNames",
            titleKey: "Show names below icons",
            titleText: "\(Constants.displayName) Bar show names below icons",
            descriptionText: String(localized: "The names get larger with the item size."),
            pane: .thawBar,
            sectionKey: nil,
            sectionText: nil,
            keywords: String(
                localized: "ice bar, thaw bar, names, labels, titles, text, app name",
                comment: "Words that find the Thaw Bar show names below icons setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "displays.thawBarItemSpacing",
            titleKey: "Item spacing",
            titleText: "\(Constants.displayName) Bar item spacing",
            descriptionText: String(localized: "Space added between items in the \(Constants.displayName) Bar. It doesn't change the menu bar spacing."),
            pane: .thawBar,
            sectionKey: nil,
            sectionText: nil,
            keywords: String(
                localized: "ice bar, thaw bar, spacing, gap, padding, space between items",
                comment: "Words that find the Thaw Bar item spacing setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "displays.thawBarTrimsItemMargins",
            titleKey: "Trim space around items",
            titleText: "\(Constants.displayName) Bar trim space around items",
            descriptionText: String(localized: "Removes the empty space around each item, so items are spaced evenly. When this is off, items keep the space they have in the menu bar."),
            pane: .thawBar,
            sectionKey: nil,
            sectionText: nil,
            keywords: String(
                localized: "ice bar, thaw bar, trim, margins, even, spacing, gap",
                comment: "Words that find the Thaw Bar trim space around items setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "displays.itemSpacing",
            title: "Menu bar item spacing",
            descriptionText: String(localized: "The space between menu bar items on each display. Applying a change can restart apps with menu bar items."),
            pane: .displays,
            section: "Menu bar item spacing",
            keywords: String(
                localized: "spacing, padding, menu bar, items, gap",
                comment: "Words that find the Menu bar item spacing setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "displays.spacingApplyMode",
            title: "When spacing changes",
            descriptionText: String(localized: "Choose whether a spacing change asks first, restarts menu bar apps right away, or waits until they restart."),
            pane: .displays,
            section: "Menu bar item spacing",
            keywords: String(
                localized: "spacing, confirm, relaunch, restart, apps, without, immediate, next restart, when applying spacing",
                comment: "Words that find the When spacing changes setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "displays.template",
            title: "Template for new displays",
            descriptionText: String(localized: "The \(Constants.displayName) Bar settings and spacing new displays start with, and a button that applies them to every display."),
            pane: .displays,
            section: "Template for new displays",
            keywords: String(
                localized: "template, global, new displays, all displays, apply to all, default, customized, use template",
                comment: "Words that find the Template for new displays setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "displays.wideDisplayRule",
            title: "Show every item on wide displays",
            descriptionText: String(localized: "Keeps hidden items in the menu bar while it is on a display at least the width you choose."),
            pane: .displays,
            section: "Wide displays",
            keywords: String(
                localized: "wide, large, big, external, monitor, screen size, width, show all, every item",
                comment: "Words that find the Show every item on wide displays setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
    ]
}
