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

    @Test("Search matches titles in the app's language, and keeps matching the English ones")
    func searchMatchesLocalizedTitles() {
        // Building a model looks up every title, so the queries share one per language.
        let german = SearchModel(locale: Locale(identifier: "de"))
        let english = SearchModel(locale: Locale(identifier: "en"))
        let found = { (searchModel: SearchModel, query: String) in
            searchModel.searchText = query
            return Set(searchModel.displayedGroups.flatMap(\.entries).map(\.id))
        }
        #expect(found(german, "Einfacher Modus").contains("general.simpleMode"))
        #expect(found(german, "Zeige \(Constants.displayName)-Symbol").contains("general.showThawIcon"))
        #expect(!found(english, "Einfacher Modus").contains("general.simpleMode"))
        #expect(found(german, "\(Constants.displayName) Bar location").contains("displays.thawBarLocation"))
    }

    @Test("A result's title comes in the app's language, with the app's name filled in")
    func localizedTitles() throws {
        let simpleMode = try #require(SearchIndex.entry(withID: "general.simpleMode"))
        #expect(simpleMode.localizedTitle(in: Locale(identifier: "de")) == "Einfacher Modus")
        let alwaysHidden = try #require(SearchIndex.entry(withID: "displays.useThawBarForAlwaysHidden"))
        #expect(alwaysHidden.localizedTitle(in: Locale(identifier: "en")) == "Open Always Hidden in the \(Constants.displayName) Bar")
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
        #expect(searchModel.searchText.isEmpty, "Simple Mode has no search field, so the query ends with the switch")
        searchModel.searchText = "zen mode"
        #expect(Set(found()).isDisjoint(with: SearchIndex.fullModeOnlyIDs))
        searchModel.searchText = "spacing"
        #expect(found().contains("displays.itemSpacing"), "a row Simple Mode keeps still shows")
        searchModel.searchText = "unread"
        #expect(found().contains("general.showHiddenAppBadges"), "the badges are on by default, so Simple Mode can turn them off")
    }

    @Test("Search offers Hiding method only where macOS allows Full", arguments: [true, false])
    func searchSkipsHidingMethodWithoutFull(isFullAvailable: Bool) {
        let searchModel = SearchModel()
        searchModel.isFullHidingAvailable = isFullAvailable
        searchModel.searchText = "hiding method"
        let found = searchModel.displayedGroups.flatMap(\.entries).map(\.id)
        #expect(found.contains("advanced.enableNativeAppHiding") == isFullAvailable)
    }

    @Test("In Simple Mode a folded page's result is listed under the page that shows it")
    func searchFilesFoldedPagesUnderTheirPage() {
        let searchModel = SearchModel()
        let groupOf = { (id: String) in searchModel.displayedGroups.first { $0.entries.contains { $0.id == id } }?.pane }
        searchModel.searchText = "spacing"
        #expect(groupOf("displays.itemSpacing") == .displays)
        searchModel.isSimpleMode = true
        searchModel.searchText = "spacing"
        #expect(groupOf("displays.itemSpacing") == .general)
        searchModel.searchText = "detailed logging"
        #expect(groupOf("advanced.enableDiagnosticLogging") == .privacy)
    }

    @Test("In Simple Mode a folded page opens the page that shows it at its start, or at a search result's row", arguments: [
        (SettingsNavigationIdentifier.visibility, SettingsNavigationIdentifier.general, "general.tempShowInterval"),
        (.displays, .general, "displays.itemSpacing"),
        (.tools, .privacy, "tools.resetAllSettings"),
    ])
    func foldedPageOpensItsPage(folded: SettingsNavigationIdentifier, page: SettingsNavigationIdentifier, row: String) throws {
        let navigation = AppNavigationState()
        navigation.settingsNavigationIdentifier = folded
        #expect(navigation.settingsNavigationIdentifier == folded, "Full opens it on its own")

        navigation.foldsSettingsPages = { true }
        SettingsSearchNavigation.selectSidebarPane(.about, navigationState: navigation)
        SettingsSearchNavigation.selectSidebarPane(folded, navigationState: navigation)
        #expect(navigation.settingsNavigationIdentifier == page)
        #expect(navigation.requestedSettingsRow == SettingsSidebarPanes.simpleModeAnchor(of: folded))
        #expect(Defaults.string(forKey: .lastSettingsPane) == page.rawValue)

        navigation.requestedSettingsRow = nil
        var query = "found"
        let entry = try #require(SearchIndex.entry(withID: row))
        #expect(entry.pane == folded)
        SettingsSearchNavigation.selectSearchResult(entry, navigationState: navigation, query: &query)
        #expect(navigation.settingsNavigationIdentifier == page)
        #expect(navigation.requestedSettingsRow == row)
    }

    @Test("Simple Mode folds the open page, a saved one too, and Full keeps the page it was showing")
    func simpleModeFoldsTheOpenPage() {
        Defaults.set(true, forKey: .simpleMode)
        Defaults.set(SettingsNavigationIdentifier.tools.rawValue, forKey: .lastSettingsPane)
        let appState = AppState()
        let general = appState.settings.general
        let navigation = appState.navigationState
        general.performSetup(with: appState)
        #expect(navigation.settingsNavigationIdentifier == .privacy)
        #expect(navigation.requestedSettingsRow == SettingsSidebarPanes.simpleModeAnchor(of: .tools))

        general.simpleMode = false
        #expect(navigation.settingsNavigationIdentifier == .privacy)
        navigation.settingsNavigationIdentifier = .displays
        #expect(navigation.settingsNavigationIdentifier == .displays)
        general.simpleMode = true
        #expect(navigation.settingsNavigationIdentifier == .general)
        #expect(navigation.requestedSettingsRow == SettingsSidebarPanes.simpleModeAnchor(of: .displays))
    }

    @Test("Simple Mode's sidebar lists seven pages, calls Privacy Advanced, and has no Manage heading")
    func simpleModeList() async {
        let render = OffscreenRender(
            SettingsSidebarPaneList(navigationState: AppNavigationState(), turnedOff: SettingsSidebarPanes.fullModeOnly)
                .environment(SearchModel())
                .environment(\.settingsSimpleMode, true)
                .frame(width: size.width, height: size.height),
            size: size
        )
        let texts = await render.texts(once: "Advanced")
        for title in ["General", "Layout", "Appearance", "\(Constants.displayName) Bar", "Shortcuts", "Advanced", "About"] {
            #expect(texts.contains { $0.hasPrefix(title) }, "\(title) is listed")
        }
        for title in ["Visibility", "Displays", "Privacy", "Troubleshooting", "Manage"] {
            #expect(!texts.contains(title), "\(title) is not listed")
        }
    }

    @Test("A page with something new is tagged until it is opened, and only while its release is the latest")
    func newPagesAreTaggedUntilOpened() {
        #expect(NewFeatures.unseenPages(simpleMode: false, version: "3.2.0").isEmpty)
        #expect(NewFeatures.unseenPages(simpleMode: false, version: "3.1.0") == [.menuBarLayout, .visibility, .menuBarAppearance, .thawBar])
        #expect(NewFeatures.opened(.thawBar, simpleMode: true, version: "3.1.0") == [.menuBarAppearance])
        #expect(NewFeatures.opened(.about, simpleMode: true, version: "3.1.0") == [.menuBarAppearance])
        #expect(NewFeatures.unseenPages(simpleMode: false, version: "3.1.0") == [.menuBarLayout, .visibility, .menuBarAppearance])
    }

    @Test("A page left open while Simple Mode turns off counts as opened")
    func openPageIsSeenWhenTheModeChanges() {
        #expect(NewFeatures.opened(.menuBarLayout, simpleMode: true, version: "3.1.0") == [.menuBarAppearance, .thawBar])
        #expect(NewFeatures.opened(.menuBarLayout, simpleMode: false, version: "3.1.0") == [.visibility, .menuBarAppearance, .thawBar])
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
