//
//  SettingsSearchResultsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import Testing
@testable import Thaw

/// What settings search shows beside the sidebar, and how a chosen result is shown on its page,
/// drawn off screen.
@MainActor
@Suite("Settings search results", .serialized, .scratchDefaults)
struct SettingsSearchResultsTests {
    private static let size = CGSize(width: 760, height: 1200)

    private func render(_ view: some View) -> OffscreenRender<AnyView> {
        OffscreenRender(AnyView(view.frame(width: Self.size.width, height: Self.size.height)), size: Self.size)
    }

    @Test("The results say how many there are, and choosing one opens its page and clears the search")
    func choosingAResult() async throws {
        let navigation = AppNavigationState()
        navigation.settingsNavigationIdentifier = .about
        let searchModel = SearchModel()
        searchModel.searchText = "Simple Mode"
        let entries = searchModel.displayedGroups.flatMap(\.entries)
        let title = try #require(entries.first { $0.id == "general.simpleMode" }).localizedTitle()
        let page = render(SettingsSearchResults(navigationState: navigation).environment(searchModel).environment(AppState()))

        let result = {
            page.elements().first {
                OffscreenAccessibility.role(of: $0) == .button
                    && OffscreenAccessibility.label(of: $0)?.hasPrefix(title) == true
            }
        }
        await page.settle { result() != nil }
        let count = String(AttributedString(localized: "^[\(entries.count) result](inflect: true)").characters)
        #expect(page.texts().contains { $0.hasPrefix(count) })

        OffscreenAccessibility.press(try #require(result()))
        #expect(navigation.settingsNavigationIdentifier == .general)
        #expect(navigation.requestedSettingsRow == "general.simpleMode")
        #expect(searchModel.searchText.isEmpty)
    }

    @Test("A search that finds nothing quotes what was searched")
    func nothingFound() async throws {
        let searchModel = SearchModel()
        searchModel.searchText = "zzzzzzzzzz"
        try #require(searchModel.displayedGroups.isEmpty)
        let page = render(SettingsSearchResults(navigationState: AppNavigationState()).environment(searchModel).environment(AppState()))
        #expect(await page.texts(once: "zzzzzzzzzz").contains { $0.contains(String(localized: "No settings match “\("zzzzzzzzzz")”")) })
    }

    @Test("A page takes the row a result asks for, and marks it only for as long as it flashes")
    func requestedRowFlashes() async throws {
        let appState = AppState()
        let navigation = appState.navigationState
        let row = "test.row"
        let page = render(
            ScrollView {
                VStack {
                    Text(verbatim: "Another row").frame(height: 2000)
                    Text(verbatim: "Found row").settingsSearchAnchor(row)
                }
            }
            .modifier(SettingsSearchScroller(navigationState: navigation))
            .environment(appState)
        )
        _ = await page.texts(once: "Found row")

        // The mark lasts a moment, so it is watched for rather than looked for between other tests' work.
        let marked = Task {
            await waitUntil {
                navigation.highlightedSettingsRow == row
            } tracking: {
                _ = navigation.highlightedSettingsRow
            }
        }
        navigation.requestedSettingsRow = row
        await page.settle { navigation.requestedSettingsRow == nil }
        try #require(navigation.requestedSettingsRow == nil, "the page takes the request")
        await marked.value

        await page.settle { navigation.highlightedSettingsRow == nil }
        #expect(navigation.highlightedSettingsRow == nil)
    }
}
