//
//  DisplayOverview.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// What one display does, gathered from the pages that set it, for the overview on Displays.
nonisolated enum DisplayOverview {
    /// What reaches a display from outside its own settings.
    struct Facts: Hashable {
        /// The wide display rule keeps every item in the menu bar on it.
        var showsEveryItemByWidth = false
        /// Appearance's Built-in display only is on.
        var lookOnBuiltInDisplayOnly = false
        /// Nil for a display that isn't connected, which can't be asked.
        var isBuiltIn: Bool?
        /// The profile it switches to.
        var profile: ProfileChoice?
        /// How many of its Spaces have a choice of their own on the Spaces tab.
        var spacesWithSettings = 0
    }

    struct ProfileChoice: Hashable {
        let id: UUID
        let name: String
    }

    enum RowKind: Hashable {
        case spacing, hiddenItems, look, profile, spaces
    }

    /// One row: what it says and where it opens.
    struct Row: Hashable, Identifiable {
        let kind: RowKind
        let value: Value
        let destination: Destination

        var id: RowKind {
            kind
        }

        var title: LocalizedStringResource {
            switch kind {
            case .spacing: DisplaySetting.spacing.title
            case .hiddenItems: DisplaySetting.hiddenItems.title
            case .look: "Menu bar look"
            case .profile: DisplaySetting.profile.title
            case .spaces: "Spaces with their own settings"
            }
        }
    }

    enum Value: Hashable {
        case setting(DisplaySettingValue)
        case count(Int)
    }

    /// The search entry whose page, tab and row a row opens, and the display or profile that page selects.
    struct Destination: Hashable {
        let setting: String
        var selection: AppNavigationState.SettingsSelection?
    }

    /// The rows for a display, leaving out a profile, Spaces or look it can't be said to have.
    static func rows(displayID: String, configuration: DisplayThawBarConfiguration, facts: Facts) -> [Row] {
        var rows = [
            Row(kind: .spacing, value: .setting(.spacing(configuration.itemSpacingOffset)), destination: Destination(setting: "displays.itemSpacing")),
            hiddenItemsRow(displayID: displayID, configuration: configuration, facts: facts),
        ]
        if let look = lookRow(facts) {
            rows.append(look)
        }
        if let profile = facts.profile {
            rows.append(Row(
                kind: .profile,
                value: .setting(.profile(profile.name)),
                destination: Destination(setting: "profiles.switching", selection: .profile(profile.id))
            ))
        }
        if facts.spacesWithSettings > 0 {
            rows.append(Row(kind: .spaces, value: .count(facts.spacesWithSettings), destination: Destination(setting: "spaces.hideInThisSpace")))
        }
        return rows
    }

    /// Where hidden items appear as the display behaves now, opening the switch that decides it.
    private static func hiddenItemsRow(displayID: String, configuration: DisplayThawBarConfiguration, facts: Facts) -> Row {
        let onDisplay = AppNavigationState.SettingsSelection.display(displayID)
        let (place, destination): (DisplayHiddenItems, Destination) = if configuration.useThawBar {
            (.thawBar, Destination(setting: "displays.useThawBar", selection: onDisplay))
        } else if configuration.alwaysShowHiddenItems {
            (.alwaysInMenuBar, Destination(setting: "displays.alwaysShowHiddenItems", selection: onDisplay))
        } else if facts.showsEveryItemByWidth {
            (.alwaysInMenuBar, Destination(setting: "displays.wideDisplayRule"))
        } else {
            (.menuBar, Destination(setting: "displays.useThawBar", selection: onDisplay))
        }
        return Row(kind: .hiddenItems, value: .setting(.hiddenItems(place)), destination: destination)
    }

    /// With Built-in display only on, a display that isn't connected can't be told apart, so it gets no row.
    private static func lookRow(_ facts: Facts) -> Row? {
        guard facts.lookOnBuiltInDisplayOnly else {
            return Row(kind: .look, value: .setting(.look(isShown: true)), destination: Destination(setting: "pane.menuBarAppearance"))
        }
        guard let isBuiltIn = facts.isBuiltIn else { return nil }
        return Row(kind: .look, value: .setting(.look(isShown: isBuiltIn)), destination: Destination(setting: "appearance.showLookOnBuiltInDisplayOnly"))
    }

    /// The other displays set differently from this one, the ones Copy Settings From has something to copy from.
    static func copySources(
        for displayID: String,
        in displays: [DisplaySettingsManager.DisplayInfo],
        configuration: (String) -> DisplayThawBarConfiguration
    ) -> [DisplaySettingsManager.DisplayInfo] {
        let own = configuration(displayID)
        return displays.filter { $0.id != displayID && configuration($0.id) != own }
    }

    /// The Spaces on a display that have a choice of their own. With separate Spaces off, macOS files every
    /// Space under one identifier that is no display's, and those Spaces show on every display.
    static func spacesWithSettings(
        on displayID: String,
        knownDisplayIDs: Set<String>,
        choices: SpaceMenuBarChoices,
        spaces: [Bridging.ManagedSpace]
    ) -> Int {
        spaces.count { space in
            let isOnDisplay = space.displayIdentifier == displayID || !knownDisplayIDs.contains(space.displayIdentifier)
            return isOnDisplay && !choices.choice(forKey: space.persistentKey).isEmpty
        }
    }
}

extension DisplayOverview.Value {
    var text: String {
        switch self {
        case let .setting(value): value.text
        case let .count(count): count.formatted()
        }
    }
}
