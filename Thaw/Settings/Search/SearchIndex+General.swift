//
//  SearchIndex+General.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

nonisolated extension SearchIndex {
    // MARK: General Settings

    static let generalEntries: [SearchEntry] = [
        SearchEntry(
            id: "general.launchAtLogin",
            title: "Launch at Login",
            descriptionText: nil,
            pane: .general,
            keywords: String(
                localized: "launch, login, startup, auto, start",
                comment: "Words that find the Launch at Login setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "general.simpleMode",
            title: "Simple Mode",
            descriptionText: String(localized: "Shows the core settings and leaves out modules, profiles and extras such as item groups, spacers, Zen Mode and swapping. What it leaves out keeps working as you set it."),
            pane: .general,
            keywords: String(
                localized: "simple, mode, basic, essential, minimal, advanced, hide, drag",
                comment: "Words that find the Simple Mode setting in Settings search, separated by commas."
            ).searchTerms,
            property: .general("simpleMode")
        ),
        SearchEntry(
            id: "general.lockThawBarPosition",
            titleKey: "Lock \(Constants.displayName) Bar position",
            titleText: "Lock \(Constants.displayName) Bar position",
            descriptionText: String(localized: "Keeps the \(Constants.displayName) Bar where it opens. Turn off to drag it by its background."),
            pane: .thawBar,
            sectionKey: "Options for all displays",
            sectionText: "Options for all displays",
            keywords: String(
                localized: "lock, drag, move, pin, bar, position",
                comment: "Words that find the Lock Thaw Bar position setting in Settings search, separated by commas."
            ).searchTerms,
            property: .thawBar("lockThawBarPosition")
        ),
        SearchEntry(
            id: "general.showDockIconWithSettings",
            title: "Show Dock icon while Settings is open",
            descriptionText: String(localized: "Off, Thaw stays out of the Dock and its recent apps."),
            pane: .general,
            section: "App",
            keywords: String(
                localized: "dock, icon, recent apps, app switcher",
                comment: "Words that find the Show Dock icon while Settings is open setting in Settings search, separated by commas."
            ).searchTerms,
            property: .general("showDockIconWithSettings")
        ),
        SearchEntry(
            id: "general.showSettingDescriptions",
            title: "Show setting descriptions",
            descriptionText: String(localized: "Explains what a setting does directly beneath it."),
            pane: .general,
            section: "Language and theme",
            keywords: String(
                localized: "descriptions, captions, details, help, annotations, explanations",
                comment: "Words that find the Show setting descriptions setting in Settings search, separated by commas."
            ).searchTerms,
            property: .general("showSettingDescriptions")
        ),
        SearchEntry(
            id: "general.settingsAppearance",
            title: "Settings theme",
            descriptionText: String(localized: "Applies to Settings and onboarding. Black suits OLED displays."),
            pane: .general,
            section: "Language and theme",
            keywords: String(
                localized: "appearance, theme, system, match, macos, automatic, light, dark, dark mode, black, oled, background",
                comment: "Words that find the Settings theme setting in Settings search, separated by commas."
            ).searchTerms,
            property: .general("settingsAppearance")
        ),
        SearchEntry(
            id: "general.textSize",
            title: "Text size",
            descriptionText: String(localized: "Sizes the text in Settings and in \(Constants.displayName)'s panels. The menu bar keeps its own size."),
            pane: .general,
            section: "Language and theme",
            keywords: String(
                localized: "text, font, size, zoom, bigger, smaller, larger, scale, readability",
                comment: "Words that find the Text size setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "general.showThawIcon",
            titleKey: "Show \(Constants.displayName) icon",
            titleText: "Show \(Constants.displayName) icon",
            descriptionText: String(localized: "Show the \(Constants.displayName) icon in the menu bar, and choose what a click, double-click or right-click on it does."),
            pane: .general,
            sectionKey: nil,
            sectionText: nil,
            keywords: String(
                localized: "icon, show, menu bar, status item",
                comment: "Words that find the Show Thaw icon setting in Settings search, separated by commas."
            ).searchTerms,
            property: .general("showThawIcon")
        ),
        SearchEntry(
            id: "general.showHiddenAppBadges",
            titleKey: "Show notification badges from hidden apps on the \(Constants.displayName) icon",
            titleText: "Show notification badges from hidden apps on the \(Constants.displayName) icon",
            descriptionText: String(localized: "When a hidden app has a badge on its Dock icon, such as unread messages, a dot appears on the \(Constants.displayName) icon and the \(Constants.displayName) Bar and the right-click pane show the badge."),
            pane: .general,
            sectionKey: nil,
            sectionText: nil,
            keywords: String(
                localized: "badge, notification, unread, dock, dot, count, hidden",
                comment: "Words that find the Show notification badges from hidden apps setting in Settings search, separated by commas."
            ).searchTerms,
            property: .general("showHiddenAppBadges")
        ),
        SearchEntry(
            id: "general.iconLibrary",
            title: "Icon packs",
            descriptionText: String(localized: "Icons you add here can be chosen wherever you pick an image for the menu bar."),
            pane: .general,
            section: "Your icons",
            keywords: String(
                localized: "icon, pack, library, image, custom, import, folder, svg, png",
                comment: "Words that find the Icon packs setting in Settings search, separated by commas."
            ).searchTerms,
            property: nil
        ),
        SearchEntry(
            id: "general.searchOnThawIconClick",
            titleKey: "Click the \(Constants.displayName) icon to search",
            titleText: "Click the \(Constants.displayName) icon to search",
            descriptionText: String(localized: "A click on the icon opens Search Menu Bar Items instead of showing the hidden items."),
            pane: .general,
            sectionKey: nil,
            sectionText: nil,
            keywords: String(
                localized: "search, find, click, icon, gesture",
                comment: "Words that find the Click the Thaw icon to search setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("searchOnThawIconClick")
        ),
        SearchEntry(
            id: "visibility.swapOnThawIconClick",
            title: "Click the Thaw icon to swap",
            descriptionText: String(localized: "A click on the icon swaps your shown and hidden items."),
            pane: .general,
            keywords: String(
                localized: "swap, click, icon, trade, gesture",
                comment: "Words that find the Click the Thaw icon to swap setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("swapOnThawIconClick")
        ),
        SearchEntry(
            id: "advanced.showAlwaysHiddenOnIconDoubleClick",
            title: "Double-click Thaw icon",
            descriptionText: String(localized: "Double-click the \(Constants.displayName) icon to show Always Hidden items."),
            pane: .general,
            keywords: String(
                localized: "double-click, double click, icon, always hidden, reveal, gesture, option-click, option click",
                comment: "Words that find the Double-click Thaw icon setting in Settings search, separated by commas."
            ).searchTerms,
            property: .visibility("showAlwaysHiddenOnIconDoubleClick")
        ),
        SearchEntry(
            id: "general.iconPanePlacement",
            title: "Right-click",
            descriptionText: String(localized: "A right click on the icon opens the \(Constants.displayName) menu, or the pane with your menu bar's apps, under the icon or as a sidebar down the edge of the screen."),
            pane: .general,
            keywords: String(
                localized: "pane, sidebar, right click, right-click, control-click, menu, panel, placement, edge, gesture",
                comment: "Words that find the Right-click pane setting in Settings search, separated by commas."
            ).searchTerms,
            property: .general("iconPanePlacement")
        ),
        SearchEntry(
            id: "general.thawIcon",
            titleKey: "\(Constants.displayName) icon",
            titleText: "\(Constants.displayName) icon",
            descriptionText: String(localized: "Choose a custom icon to show in the menu bar."),
            pane: .general,
            sectionKey: nil,
            sectionText: nil,
            keywords: String(
                localized: "icon, picker, custom, image",
                comment: "Words that find the Thaw icon setting in Settings search, separated by commas."
            ).searchTerms,
            property: .general("thawIcon")
        ),
        SearchEntry(
            id: "general.customThawIconIsTemplate",
            title: "Custom icon uses dynamic appearance",
            descriptionText: String(localized: "Display the icon as a monochrome image that dynamically adjusts to match the menu bar's appearance."),
            pane: .general,
            keywords: String(
                localized: "template, monochrome, dark mode, custom icon",
                comment: "Words that find the Custom icon uses dynamic appearance setting in Settings search, separated by commas."
            ).searchTerms,
            property: .general("customThawIconIsTemplate")
        ),
        SearchEntry(
            id: "general.thawBarLocationOnHotkey",
            title: "When opened by a shortcut",
            descriptionText: String(localized: "Choose whether a shortcut opens the \(Constants.displayName) Bar where Location says or centered on the pointer."),
            pane: .thawBar,
            section: "Options for all displays",
            keywords: String(
                localized: "ice bar, thaw bar, mouse, pointer, hotkey, shortcut, keyboard, location, show at mouse pointer",
                comment: "Words that find the When opened by a shortcut setting in Settings search, separated by commas."
            ).searchTerms,
            property: .thawBar("thawBarLocationOnHotkey")
        ),
        SearchEntry(
            id: "general.useThawBarOnNotchOverflow",
            title: "Open items the notch pushes out in the Thaw Bar",
            descriptionText: String(localized: "When items don't fit beside the notch, the \(Constants.displayName) Bar shows the ones macOS pushed out."),
            pane: .thawBar,
            keywords: String(
                localized: "ice bar, thaw bar, notch, overflow, fit, pushed out, too many items, when there isn't room",
                comment: "Words that find the Open items the notch pushes out in the Thaw Bar setting in Settings search, separated by commas."
            ).searchTerms,
            property: .thawBar("useThawBarOnNotchOverflow")
        ),
        SearchEntry(
            id: "general.thawBarHandOff",
            title: "Show hidden items in an approved app",
            descriptionText: String(localized: "An app you approved in Privacy can show these items itself, in the notch for example."),
            pane: .thawBar,
            section: "Options for all displays",
            keywords: String(
                localized: "ice bar, thaw bar, notch, hand off, partner, approved app, links",
                comment: "Words that find the Show hidden items in an approved app setting in Settings search, separated by commas."
            ).searchTerms,
            property: .thawBar("thawBarHandOff")
        ),
    ]
}
