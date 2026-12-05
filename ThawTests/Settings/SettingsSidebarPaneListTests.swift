//
//  SettingsSidebarPaneListTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

/// The settings sidebar: its rows, how it opens pages, and how it draws them.
@Suite("Settings sidebar list", .serialized, .scratchDefaults)
@MainActor
struct SettingsSidebarPaneListTests {
    private let size = CGSize(width: ThawSidebar<SettingsNavigationIdentifier, EmptyView>.width, height: 900)

    private func render(
        _ navigation: AppNavigationState,
        searchModel: SearchModel
    ) -> OffscreenRender<some View> {
        OffscreenRender(
            SettingsSidebarPaneList(navigationState: navigation)
                .environment(searchModel)
                .frame(width: size.width, height: size.height),
            size: size
        )
    }

    @Test("A group is known by its first page, and only a page row selects a page")
    func rowIdentities() {
        #expect(SettingsSidebarPanes.groups.map(\.id) == [.general, .profiles, .modules, .about])
        #expect(SettingsSidebarRow.heading("Manage").page == nil)
        #expect(SettingsSidebarRow.gap.page == nil)
        #expect(SettingsSidebarRow.page(.tools).page == .tools)
    }

    @Test("Opening a page clears the search, even when the page is already open")
    func openClearsSearch() {
        let navigation = AppNavigationState()
        let searchModel = SearchModel()
        navigation.requestedSettingsSection = "Repair"
        searchModel.searchText = "hide"
        SettingsSidebarPanes.open(.privacy, searchModel: searchModel, navigationState: navigation)
        #expect(navigation.settingsNavigationIdentifier == .privacy)
        #expect(searchModel.searchText.isEmpty)
        #expect(navigation.requestedSettingsSection == nil, "a leftover search request is dropped")
        searchModel.searchText = "hide"
        SettingsSidebarPanes.open(.privacy, searchModel: searchModel, navigationState: navigation)
        #expect(searchModel.searchText.isEmpty)
    }

    @Test("Search leaves out the pages whose module is off, and brings them back when it turns on")
    func searchSkipsTurnedOffPages() {
        let searchModel = SearchModel()
        searchModel.searchText = "profile"
        #expect(searchModel.displayedGroups.contains { $0.pane == .profiles }, "the query finds the Profiles page")

        searchModel.turnedOffPanes = SettingsSidebarPanes.panesTurnedOff(isEnabled: { _ in true }, profilesOn: false)
        #expect(!searchModel.displayedGroups.contains { $0.pane == .profiles })
        #expect(searchModel.displayedGroups.contains { $0.pane == .modules }, "Modules, where it turns back on, still shows")

        searchModel.turnedOffPanes = []
        #expect(searchModel.displayedGroups.contains { $0.pane == .profiles })
    }

    @Test("In Simple Mode search leaves out the rows it hides on the pages it keeps")
    func searchSkipsRowsSimpleModeHides() {
        for id in SearchIndex.fullModeOnlyIDs {
            #expect(SearchIndex.entry(withID: id) != nil, "\(id) names no search entry")
        }
        let searchModel = SearchModel()
        searchModel.searchText = "zen mode"
        let found = { searchModel.displayedGroups.flatMap(\.entries).map(\.id) }
        #expect(found().contains("hotkeys.toggleZenMode"))

        searchModel.isSimpleMode = true
        #expect(Set(found()).isDisjoint(with: SearchIndex.fullModeOnlyIDs))
        searchModel.searchText = "spacing"
        #expect(found().contains("displays.itemSpacing"), "a row Simple Mode keeps still shows")
    }

    @Test("A section a search left unused is dropped when another page opens")
    func leftoverSectionIsDroppedOnAnotherPage() throws {
        let navigation = AppNavigationState()
        navigation.settingsNavigationIdentifier = .general
        var query = "sections"
        let entry = try #require(SearchIndex.entries.first { $0.pane == .menuBarLayout && $0.sectionText != nil })
        SettingsSearchNavigation.selectSearchResult(entry, navigationState: navigation, query: &query)
        #expect(navigation.requestedSettingsSection == entry.sectionText)

        navigation.settingsNavigationIdentifier = .hotkeys
        #expect(navigation.requestedSettingsSection == nil)
    }

    @Test("An arrow key lands where the rows say, and opening it clears the search; a move that goes nowhere keeps it")
    func arrowKeys() throws {
        let navigation = AppNavigationState()
        let searchModel = SearchModel()
        searchModel.searchText = "hide"
        navigation.settingsNavigationIdentifier = .about
        #expect(SettingsSidebarRow.page(moving: .down, from: .about, in: SettingsSidebarPanes.rows) == nil)
        #expect(searchModel.searchText == "hide")
        let next = try #require(SettingsSidebarRow.page(moving: .up, from: .about, in: SettingsSidebarPanes.rows))
        SettingsSidebarPanes.open(next, searchModel: searchModel, navigationState: navigation)
        #expect(navigation.settingsNavigationIdentifier == .tools)
        #expect(searchModel.searchText.isEmpty)
    }

    @Test("The selection fill follows the open page, and no row is filled while searching")
    func drawsTheSelection() async throws {
        let navigation = AppNavigationState()
        let searchModel = SearchModel()
        navigation.settingsNavigationIdentifier = .general
        let render = render(navigation, searchModel: searchModel)
        let onGeneral = try render.pixels()
        #expect(onGeneral.contains { $0 != 0 }, "the list draws something")

        navigation.settingsNavigationIdentifier = .privacy
        await render.settle { (try? render.pixels()) != onGeneral }
        let onPrivacy = try render.pixels()
        #expect(onPrivacy != onGeneral)

        searchModel.searchText = "spacing"
        await render.settle { (try? render.pixels()) != onPrivacy }
        let searching = try render.pixels()
        #expect(searching != onPrivacy)
        #expect(searching != onGeneral)

        searchModel.searchText = "   "
        await render.settle { (try? render.pixels()) == onPrivacy }
        #expect(try render.pixels() == onPrivacy, "a blank search is not a search")
    }
}
