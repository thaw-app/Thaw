//
//  SettingsSearchNavigation.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Coordinates settings search and sidebar selection so disclosure requests
/// cannot leak into a later, unrelated navigation.
@MainActor
enum SettingsSearchNavigation {
    static func selectSearchResult(
        _ entry: SearchEntry,
        navigationState: AppNavigationState,
        query: inout String
    ) {
        // A note whose row never showed must not turn up on a later visit to it.
        navigationState.settingsRowNote = nil
        navigationState.requestedSettingsDisclosure = entry.disclosure
        navigationState.requestedSettingsSelection = nil
        // A whole page has no row to scroll to. Set ahead of the page, so a page Simple Mode
        // shows inside another scrolls to this row rather than to where the page starts.
        navigationState.requestedSettingsRow = entry.id.hasPrefix("pane.") ? nil : entry.id
        navigationState.settingsNavigationIdentifier = entry.pane
        navigationState.requestedSettingsSection = entry.sectionText
        query = ""
    }

    /// Opens a result a person chose. When its row isn't on the page because another setting is off, this
    /// opens that setting instead and says what to turn on; it changes nothing itself.
    static func openSearchResult(
        _ entry: SearchEntry,
        state: SettingsSearchState,
        navigationState: AppNavigationState,
        query: inout String
    ) {
        let target = SettingsSearchTarget(for: entry.id, state: state)
        guard let shown = SearchIndex.entry(withID: target.row) else { return }
        selectSearchResult(shown, navigationState: navigationState, query: &query)
        navigationState.requestedSettingsSelection = target.display.map { .display($0) }
        navigationState.settingsRowNote = target.note.map { SettingsRowNote(row: target.row, text: $0) }
    }

    /// Opens a setting's page and tab and scrolls to its row, as its search result does, for a button that points at it.
    /// A selection has the page open on that display or profile.
    static func showSetting(
        _ id: String,
        selecting selection: AppNavigationState.SettingsSelection? = nil,
        navigationState: AppNavigationState
    ) {
        guard let entry = SearchIndex.entry(withID: id) else { return }
        var query = ""
        selectSearchResult(entry, navigationState: navigationState, query: &query)
        navigationState.requestedSettingsSelection = selection
    }

    /// The requested selection, once, if the page has a use for it.
    static func consumeSelection<Selected>(
        navigationState: AppNavigationState,
        matching: (AppNavigationState.SettingsSelection) -> Selected?
    ) -> Selected? {
        guard let selection = navigationState.requestedSettingsSelection, let selected = matching(selection) else {
            return nil
        }
        navigationState.requestedSettingsSelection = nil
        return selected
    }

    static func selectSidebarPane(
        _ pane: SettingsNavigationIdentifier,
        navigationState: AppNavigationState
    ) {
        guard navigationState.settingsNavigationIdentifier != pane else {
            return
        }
        navigationState.requestedSettingsDisclosure = nil
        navigationState.requestedSettingsSection = nil
        navigationState.requestedSettingsRow = nil
        navigationState.requestedSettingsSelection = nil
        navigationState.settingsNavigationIdentifier = pane
    }

    /// The requested section, once, if tabFor finds a tab holding it.
    static func consumeSection<Tab>(
        navigationState: AppNavigationState,
        tabFor: (String) -> Tab?
    ) -> Tab? {
        guard let section = navigationState.requestedSettingsSection, let tab = tabFor(section) else {
            return nil
        }
        navigationState.requestedSettingsSection = nil
        return tab
    }

    /// The requested disclosure's tab, once, if tabFor finds one.
    static func consumeDisclosure<Tab>(
        navigationState: AppNavigationState,
        tabFor: (AppNavigationState.SettingsDisclosure) -> Tab?
    ) -> Tab? {
        guard let disclosure = navigationState.requestedSettingsDisclosure, let tab = tabFor(disclosure) else {
            return nil
        }
        navigationState.requestedSettingsDisclosure = nil
        return tab
    }
}
