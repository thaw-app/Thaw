//
//  SettingsSearchTargetTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import Testing
@testable import Thaw

/// A result whose row another setting hides opens that setting instead.
@MainActor
@Suite("Settings search targets", .serialized, .scratchDefaults)
struct SettingsSearchTargetTests {
    private nonisolated static let ready = SettingsSearchState(openedDisplay: "A", barDisplay: "A")

    private nonisolated static func state(_ change: (inout SettingsSearchState) -> Void) -> SettingsSearchState {
        var state = ready
        change(&state)
        return state
    }

    @Test("With everything on, each result opens its own row and says nothing")
    func ownRow() {
        for entry in SearchIndex.entries where entry.id != "displays.useThawBarForAlwaysHidden" {
            let target = SettingsSearchTarget(for: entry.id, state: Self.ready)
            #expect(target.row == entry.id)
            #expect(target.note == nil)
        }
    }

    @Test("A row that another setting hides opens that setting and says what to turn on", arguments: [
        ("visibility.showOnHoverDelay", "general.showOnHover", state { $0.showsOnHover = false }),
        ("visibility.tooltipDelay", "general.showMenuBarTooltips", state { $0.showsItemNames = false }),
        ("general.iconPanePlacement", "general.showThawIcon", state { $0.showsIcon = false }),
        ("general.customThawIconIsTemplate", "general.showThawIcon", state { $0.showsIcon = false }),
        ("general.customThawIconIsTemplate", "general.thawIcon", state { $0.usesCustomIcon = false }),
        ("appearance.isInset", "appearance.shape", state { $0.hasShape = false }),
        ("displays.thawBarItemSize", "displays.useThawBar", state { $0.barDisplay = nil }),
        ("displays.useThawBarForAlwaysHidden", "advanced.enableAlwaysHiddenSection", state { $0.isAlwaysHiddenOn = false }),
        ("displays.useThawBarForAlwaysHidden", "displays.useThawBar", ready),
    ])
    func prerequisite(id: String, row: String, state: SettingsSearchState) {
        let target = SettingsSearchTarget(for: id, state: state)
        #expect(target.row == row)
        #expect(target.note != nil)
        #expect(SearchIndex.entry(withID: id) != nil && SearchIndex.entry(withID: row) != nil)
    }

    @Test("A Thaw Bar row opens on a display that uses the bar, when the first one doesn't")
    func displayWithTheBar() {
        let target = SettingsSearchTarget(for: "displays.thawBarLayout", state: Self.state { $0.barDisplay = "B" })
        #expect(target.row == "displays.thawBarLayout")
        #expect(target.display == "B")
        #expect(target.note == nil)
    }

    @Test("Opening such a result changes no setting, and its note waits for the row it is about")
    func opensThePrerequisite() throws {
        let appState = AppState()
        appState.settings.visibility.showOnHover = false
        let navigation = appState.navigationState
        var query = "hover"
        let delay = try #require(SearchIndex.entry(withID: "visibility.showOnHoverDelay"))
        SettingsSearchNavigation.openSearchResult(delay, state: SettingsSearchState(appState: appState), navigationState: navigation, query: &query)
        #expect(navigation.requestedSettingsRow == "general.showOnHover")
        #expect(navigation.settingsRowNote?.row == "general.showOnHover")
        #expect(query.isEmpty)
        #expect(!appState.settings.visibility.showOnHover)

        appState.settings.visibility.showOnHover = true
        SettingsSearchNavigation.openSearchResult(delay, state: SettingsSearchState(appState: appState), navigationState: navigation, query: &query)
        #expect(navigation.requestedSettingsRow == "visibility.showOnHoverDelay")
        #expect(navigation.settingsRowNote == nil)
    }

    @Test("A note whose row never showed is dropped by the next jump")
    func staleNoteIsDropped() {
        let navigation = AppState().navigationState
        navigation.settingsRowNote = SettingsRowNote(row: "general.showOnHover", text: "Old")
        SettingsSearchNavigation.showSetting("general.showOnHover", navigationState: navigation)
        #expect(navigation.requestedSettingsRow == "general.showOnHover")
        #expect(navigation.settingsRowNote == nil)
    }
}
