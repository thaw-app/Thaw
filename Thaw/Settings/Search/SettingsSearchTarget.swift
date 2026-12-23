//
//  SettingsSearchTarget.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// What a row says when a search opened it in place of a setting it controls.
nonisolated struct SettingsRowNote: Identifiable {
    let row: String
    let text: LocalizedStringResource

    var id: String {
        row
    }
}

/// The settings that decide whether a searched row is on its page.
nonisolated struct SettingsSearchState: Equatable {
    var showsIcon = true
    var usesCustomIcon = true
    var showsOnHover = true
    var showsItemNames = true
    var hasShape = true
    var isAlwaysHiddenOn = true
    /// The display the Thaw Bar page opens on, and the first one that uses the bar.
    var openedDisplay: String?
    var barDisplay: String?
    /// The display the Thaw Bar page opens on shows hidden items in the bar.
    var openedDisplayUsesBar = true
}

/// The row a search result opens: its own, or the setting to turn on first.
nonisolated struct SettingsSearchTarget {
    let row: String
    var display: String?
    var note: LocalizedStringResource?

    private init(row: String, display: String? = nil, note: LocalizedStringResource? = nil) {
        self.row = row
        self.display = display
        self.note = note
    }

    init(for id: String, state: SettingsSearchState) {
        self = Self.missing(id, state: state) ?? Self(row: id)
    }

    /// Where to go when id's row isn't on its page; nil when it is.
    private static func missing(_ id: String, state: SettingsSearchState) -> Self? {
        switch id {
        case "general.thawIcon", "general.searchOnThawIconClick", "visibility.swapOnThawIconClick",
             "advanced.showAlwaysHiddenOnIconDoubleClick", "general.iconPanePlacement":
            state.showsIcon ? nil : iconIsOff
        case "general.customThawIconIsTemplate":
            customIconSwitch(state)
        case "visibility.showOnHoverDelay":
            state.showsOnHover ? nil : Self(row: "general.showOnHover", note: "Turn on Hover to set the hover delay.")
        case "visibility.tooltipDelay":
            state.showsItemNames ? nil : Self(row: "general.showMenuBarTooltips", note: "Turn this on to set the name delay.")
        case "appearance.isInset":
            state.hasShape ? nil : Self(row: "appearance.shape", note: "Choose a shape to use this setting.")
        case "displays.useThawBarForAlwaysHidden":
            alwaysHiddenSwitch(state)
        case "displays.thawBarLocation", "displays.thawBarLayout", "displays.thawBarItemSize",
             "displays.thawBarItemSpacing", "displays.thawBarTrimsItemMargins", "displays.thawBarShowsItemNames":
            barRow(id, state: state)
        default:
            nil
        }
    }

    private static func customIconSwitch(_ state: SettingsSearchState) -> Self? {
        guard state.showsIcon else { return iconIsOff }
        return state.usesCustomIcon
            ? nil
            : Self(row: "general.thawIcon", note: "Choose a custom icon to change how it adapts to the menu bar.")
    }

    private static func alwaysHiddenSwitch(_ state: SettingsSearchState) -> Self? {
        guard state.isAlwaysHiddenOn else {
            return Self(row: "advanced.enableAlwaysHiddenSection", note: "Turn on Always Hidden to choose where it opens.")
        }
        guard state.openedDisplayUsesBar else { return nil }
        return Self(
            row: "displays.useThawBar",
            display: state.openedDisplay,
            note: "Always Hidden already opens in the \(Constants.displayName) Bar here. Choose In the menu bar to set it apart."
        )
    }

    /// A row about the bar itself, on a display that uses it.
    private static func barRow(_ id: String, state: SettingsSearchState) -> Self {
        if let display = state.barDisplay {
            return Self(row: id, display: display)
        }
        return Self(
            row: "displays.useThawBar",
            display: state.openedDisplay,
            note: "Choose In the \(Constants.displayName) Bar to change how it looks and where it opens."
        )
    }

    private static var iconIsOff: Self {
        Self(row: "general.showThawIcon", note: "Turn on the \(Constants.displayName) icon to change it and what clicking it does.")
    }
}

extension SettingsSearchState {
    @MainActor
    init(appState: AppState) {
        let settings = appState.settings
        let isAlwaysHiddenOn = settings.layout.isAlwaysHiddenSectionEnabled
        let displays = settings.displaySettings.displays
        let ordered = displays.filter(\.isConnected) + displays.filter { !$0.isConnected }
        let showsBar = { (id: String) in
            let configuration = settings.displaySettings.configuration(forUUID: id)
            return configuration.useThawBar || (configuration.useThawBarForAlwaysHidden && isAlwaysHiddenOn)
        }
        let isCustomIcon = if case .custom = settings.general.thawIcon.name { true } else { false }
        self.init(
            showsIcon: settings.general.showThawIcon,
            usesCustomIcon: isCustomIcon,
            showsOnHover: settings.visibility.showOnHover,
            showsItemNames: settings.visibility.showMenuBarTooltips,
            hasShape: appState.appearanceManager.editedConfiguration.shapeKind != .noShape,
            isAlwaysHiddenOn: isAlwaysHiddenOn,
            openedDisplay: ordered.first?.id,
            barDisplay: ordered.first { showsBar($0.id) }?.id,
            openedDisplayUsesBar: ordered.first.map { settings.displaySettings.configuration(forUUID: $0.id).useThawBar } ?? false
        )
    }
}
