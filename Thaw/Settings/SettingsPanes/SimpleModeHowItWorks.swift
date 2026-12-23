//
//  SimpleModeHowItWorks.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Simple Mode's help, naming a way back that works: the icon while it shows and a click on it
/// does that, otherwise a click in the menu bar, otherwise the shortcut.
nonisolated enum SimpleModeHowItWorks {
    static var hide: String {
        String(localized: "Hold ⌘ and drag icons to the left of the divider in your menu bar to hide them.")
    }

    /// The same, for a page that draws the menu bar's sections and takes the drag itself.
    static var hideInPicture: String {
        String(localized: "Drag icons from Visible to Hidden below to hide them. You can also hold ⌘ and drag them in your menu bar.")
    }

    static func show(showsIcon: Bool, showsOnClick: Bool, iconClick: ThawIconClickChoice = .showHiddenItems) -> String {
        if showsIcon, iconClick == .showHiddenItems {
            String(localized: "Click \(Constants.displayName)'s icon to show them again.")
        } else if showsIcon, iconClick == .swap {
            String(localized: "Click \(Constants.displayName)'s icon to swap them with the icons you see.")
        } else if showsOnClick {
            String(localized: "Click an empty part of the menu bar to show them again.")
        } else if showsIcon {
            String(localized: "Click \(Constants.displayName)'s icon to search for them.")
        } else {
            String(localized: "Use your shortcut to show them again.")
        }
    }
}

extension SimpleModeHowItWorks {
    /// The way back with these settings.
    @MainActor
    static func show(settings: AppSettings) -> String {
        show(
            showsIcon: settings.general.showThawIcon,
            showsOnClick: settings.visibility.showOnClick,
            iconClick: ThawIconClickChoice(
                swapsOnClick: settings.visibility.swapOnThawIconClick,
                searchesOnClick: settings.visibility.searchOnThawIconClick
            )
        )
    }
}
