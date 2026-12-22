//
//  ThawIconGestures.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

/// A gesture on the Thaw icon, as General's Thaw icon section lists it.
nonisolated enum ThawIconGesture: Hashable, CaseIterable, Identifiable {
    case click
    case doubleClick
    case optionClick
    /// A right click, or a Control-click, which macOS 27 routes the same way.
    case rightClick

    var id: Self {
        self
    }

    /// The gesture a press makes. Control comes first because the pane claims a Control-press before
    /// MenuBarAgent forwards it; after that, the second press of a pair is a double-click even with Option held.
    static func press(clickCount: Int, modifiers: NSEvent.ModifierFlags) -> Self {
        if modifiers.contains(.control) {
            return .rightClick
        }
        if clickCount > 1 {
            return .doubleClick
        }
        return modifiers.contains(.option) ? .optionClick : .click
    }

    var title: LocalizedStringResource {
        switch self {
        case .click: "Click"
        case .doubleClick: "Double-click"
        case .optionClick: "Option-click"
        case .rightClick: "Right-click"
        }
    }
}

/// What a gesture on the Thaw icon does.
nonisolated enum ThawIconGestureAction: Hashable {
    case showHiddenItems
    case swap
    case search
    case showAlwaysHidden
    case toggleAlwaysHidden
    /// A double-click with no action of its own: each of its clicks does what a click does.
    case repeatsClick
    case openMenu
    case openPane(PanelPlacement)
    case nothing

    var sentence: LocalizedStringResource {
        switch self {
        case .showHiddenItems: "Shows hidden items"
        case .swap: "Swaps shown and hidden items"
        case .search: "Searches menu bar items"
        case .showAlwaysHidden: "Shows Always Hidden items"
        case .toggleAlwaysHidden: "Shows or hides Always Hidden items"
        case .repeatsClick: "Counts as two clicks"
        case .openMenu: "Opens the menu"
        case .openPane(.underIcon): "Opens the pane under the icon"
        case .openPane(.sidebar): "Opens the pane as a sidebar"
        case .nothing: "Does nothing"
        }
    }
}

/// The Click row's menu, over swapOnThawIconClick and searchOnThawIconClick, which turn each other off.
nonisolated enum ThawIconClickChoice: Hashable, Identifiable, Codable {
    case showHiddenItems
    case swap
    case search

    var id: Self {
        self
    }

    init(swapsOnClick: Bool, searchesOnClick: Bool) {
        switch ControlItem.plainClickAction(identifier: .visible, swapsOnClick: swapsOnClick, searchesOnClick: searchesOnClick) {
        case .toggleSection: self = .showHiddenItems
        case .swap: self = .swap
        case .toggleSearch: self = .search
        }
    }

    /// Swapping is a Full Mode feature, so Simple Mode lists it only while it is the choice.
    static func options(simpleMode: Bool, including current: Self) -> [Self] {
        [.showHiddenItems, .swap, .search].filter { $0 != .swap || !simpleMode || current == .swap }
    }

    var action: ThawIconGestureAction {
        switch self {
        case .showHiddenItems: .showHiddenItems
        case .swap: .swap
        case .search: .search
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .showHiddenItems: "Show hidden items"
        case .swap: "Swap shown and hidden"
        case .search: "Search menu bar items"
        }
    }
}

/// What a right click on the Thaw icon opens: the menu, or the pane under the icon or as a sidebar.
nonisolated enum ThawIconRightClick: Hashable, Identifiable {
    case menu
    case pane(PanelPlacement)

    static let choices: [Self] = [.menu, .pane(.underIcon), .pane(.sidebar)]

    var id: Self {
        self
    }

    var title: LocalizedStringResource {
        switch self {
        case .menu: "Open the menu"
        case .pane(.underIcon): "Open the pane under the icon"
        case .pane(.sidebar): "Open the pane as a sidebar"
        }
    }

    var action: ThawIconGestureAction {
        switch self {
        case .menu: .openMenu
        case let .pane(placement): .openPane(placement)
        }
    }
}

/// The settings that decide what the Thaw icon's gestures do.
nonisolated struct ThawIconGestureSetup: Equatable {
    var swapsOnClick = false
    var searchesOnClick = false
    var doubleClickShowsAlwaysHidden = true
    var isAlwaysHiddenSectionEnabled = false
    var rightClick = ThawIconRightClick.pane(.underIcon)

    /// What a gesture does, decided by the rules the icon's own click handling uses.
    func action(for gesture: ThawIconGesture) -> ThawIconGestureAction {
        switch gesture {
        case .click:
            ThawIconClickChoice(swapsOnClick: swapsOnClick, searchesOnClick: searchesOnClick).action
        case .doubleClick:
            intent(clickCount: 2, modifiers: []) == .showAlwaysHidden ? .showAlwaysHidden : .repeatsClick
        case .optionClick:
            intent(clickCount: 1, modifiers: .option) == .toggleAlwaysHidden ? .toggleAlwaysHidden : .nothing
        case .rightClick:
            rightClick.action
        }
    }

    private func intent(clickCount: Int, modifiers: NSEvent.ModifierFlags) -> ControlItem.PrimaryActionIntent {
        ControlItem.menuBarAgentPrimaryActionIntent(
            identifier: .visible,
            modifierFlags: modifiers,
            clickCount: clickCount,
            usesDoubleClick: ControlItem.usesIconDoubleClickForAlwaysHidden(
                isSectionEnabled: isAlwaysHiddenSectionEnabled,
                isGestureEnabled: doubleClickShowsAlwaysHidden
            ),
            usesOptionClick: isAlwaysHiddenSectionEnabled
        )
    }
}

extension ThawIconGestureSetup {
    @MainActor
    init(settings: AppSettings) {
        self.init(
            swapsOnClick: settings.visibility.swapOnThawIconClick,
            searchesOnClick: settings.visibility.searchOnThawIconClick,
            doubleClickShowsAlwaysHidden: settings.visibility.showAlwaysHiddenOnIconDoubleClick,
            isAlwaysHiddenSectionEnabled: settings.layout.isAlwaysHiddenSectionEnabled,
            rightClick: settings.general.thawIconRightClick
        )
    }
}

extension ThawIconClickChoice {
    @MainActor
    func save(to settings: VisibilitySettings) {
        settings.swapOnThawIconClick = self == .swap
        settings.searchOnThawIconClick = self == .search
    }
}
