//
//  SettingsPaneRenderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

/// Settings pages drawn off screen against an AppState that is never started.
/// Layout and Simple Mode are left out because they preload captures from the live bar.
@MainActor
@Suite("Settings page rendering", .serialized, .scratchDefaults)
struct SettingsPaneRenderTests {
    private static let size = CGSize(width: 760, height: 2400)

    private func render(_ view: some View, appState: AppState) -> OffscreenRender<AnyView> {
        OffscreenRender(settingsPage: view, appState: appState, size: Self.size)
    }

    /// Draws the page, waits for it to put something on screen, and returns its pixels.
    private func drawnPixels(_ render: OffscreenRender<some View>) async throws -> Data {
        guard let pixels = await render.pixels(until: { $0.contains { $0 != 0 } }) else {
            Issue.record("the page draws something")
            return try render.pixels()
        }
        return pixels
    }

    /// Waits for the page to draw differently from before and records an issue if it never does.
    private func expectRedraw(
        _ render: OffscreenRender<some View>,
        from before: Data,
        _ comment: Comment? = nil,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async {
        let after = await render.pixels { $0 != before }
        #expect(after != nil, comment, sourceLocation: sourceLocation)
    }

    /// Asks the page for the tab holding each section in turn and checks that
    /// every tab draws differently from the first.
    private func expectTabsDraw(
        _ sections: [String],
        appState: AppState,
        render: OffscreenRender<some View>
    ) async throws {
        let first = try await drawnPixels(render)
        for section in sections {
            appState.navigationState.requestedSettingsSection = section
            await render.settle { appState.navigationState.requestedSettingsSection == nil }
            #expect(appState.navigationState.requestedSettingsSection == nil, "the page takes \(section)")
            await expectRedraw(render, from: first, "\(section) draws its own tab")
        }
    }

    @Test("General draws, and its switches redraw it")
    func generalPane() async throws {
        let appState = AppState()
        let settings = appState.settings
        let render = render(GeneralSettingsPane(settings: settings.general), appState: appState)
        let before = try await drawnPixels(render)
        settings.general.enableSecondaryContextMenu.toggle()
        settings.general.simpleMode.toggle()
        await expectRedraw(render, from: before)
    }

    @Test("Visibility shows the rows its choices call for, and explains the icon alone with every gesture off")
    func visibilityPane() async throws {
        let appState = AppState()
        let visibility = appState.settings.visibility
        visibility.showOnClick = false
        visibility.showOnHover = false
        visibility.showOnScroll = false
        visibility.autoRehide = false
        visibility.rehideStrategy = .smart
        let page = render(MenuBarAccessPane(settings: visibility), appState: appState)
        let shows = { (text: String) in page.texts().contains { $0.contains(text) } }

        let iconAlone = "Only the \(Constants.displayName) icon and the Show or hide hidden items shortcut"
        await page.settle { shows(iconAlone) }
        #expect(shows(iconAlone))
        #expect(!shows("Hover delay"))
        #expect(!shows("Hide after"))

        visibility.showOnHover = true
        await page.settle { shows("Hover delay") && !shows(iconAlone) }
        #expect(shows("Hover delay"))
        #expect(shows("The gestures turned on here"))

        visibility.autoRehide = true
        await page.settle { shows("Hide after") }
        #expect(shows("Hide after"))
    }

    @Test("General draws the icon's double-click choice with Always Hidden on, and changing it redraws it")
    func generalDoubleClickChoice() async throws {
        let appState = AppState()
        let settings = appState.settings
        settings.layout.enableAlwaysHiddenSection = true
        let render = render(GeneralSettingsPane(settings: settings.general), appState: appState)
        let before = try await drawnPixels(render)
        settings.visibility.showAlwaysHiddenOnIconDoubleClick.toggle()
        await expectRedraw(render, from: before)
    }

    @Test("Shortcuts draws each of its tabs")
    func hotkeysPane() async throws {
        let appState = AppState()
        let render = render(HotkeysSettingsPane(settings: appState.settings.hotkeys), appState: appState)
        try await expectTabsDraw(["Menu bar items", "Layout", "Thaw Bar"], appState: appState, render: render)
    }

    @Test("Shortcuts lists each profile on its Profiles tab, and deleting the last one opens the first tab again")
    func shortcutsProfilesTab() async throws {
        let directory = try ProfileTestDirectory.make(seeding: ["Desk"])
        defer { try? FileManager.default.removeItem(at: directory) }
        let appState = ProfileManager.$directoryOverride.withValue(directory) { AppState() }
        let profiles = appState.profileManager
        profiles.appState = appState
        profiles.rebuildProfileHotkeys()
        let page = render(HotkeysSettingsPane(settings: appState.settings.hotkeys), appState: appState)
        let swap = "Swap shown and hidden items"
        _ = await page.texts(once: swap)

        // The filter above the tabs is a segmented control too.
        let strips = { page.views(NSSegmentedControl.self).filter { $0.segmentCount >= ShortcutsTab.allCases.count - 1 } }
        let tabs = try #require(strips().first)
        tabs.selectedSegment = try #require(ShortcutsTab.allCases.firstIndex(of: .profiles))
        tabs.sendAction(tabs.action, to: tabs.target)
        #expect(await page.texts(once: "Desk").contains("Desk"))
        #expect(!page.texts().contains(swap))

        try profiles.deleteProfile(id: #require(profiles.profiles.first?.id))
        #expect(await page.texts(once: swap).contains(swap))
        let strip = { strips().first }
        await page.settle { strip()?.selectedSegment == 0 }
        #expect(strip()?.selectedSegment == 0)
        #expect(strip()?.segmentCount == ShortcutsTab.allCases.count - 1)
    }

    @Test("Displays draws each of its tabs")
    func displaysPane() async throws {
        let appState = AppState()
        let render = render(DisplaySettingsPane(displaySettings: appState.settings.displaySettings), appState: appState)
        try await expectTabsDraw(["This Space", "Wide displays"], appState: appState, render: render)
    }

    @Test("Thaw Bar draws its options for all displays")
    func thawBarPane() async throws {
        let appState = AppState()
        let render = render(ThawBarSettingsPane(displaySettings: appState.settings.displaySettings), appState: appState)
        try await expectTabsDraw(["Options for all displays"], appState: appState, render: render)
    }

    @Test("Privacy, About, Appearance, Widgets and Scripts draw")
    func remainingPanes() async throws {
        let appState = AppState()
        let settings = appState.settings
        _ = try await drawnPixels(render(PrivacySettingsPane(updatesManager: appState.updatesManager, privacySettings: settings.privacy), appState: appState))
        _ = try await drawnPixels(render(ThawAboutPane(updatesManager: appState.updatesManager), appState: appState))
        _ = try await drawnPixels(render(MenuBarAppearanceSettingsPane(appearanceManager: appState.appearanceManager), appState: appState))
        _ = try await drawnPixels(render(WidgetsSettingsPane(), appState: appState))
        _ = try await drawnPixels(render(ScriptsSettingsPane(), appState: appState))
    }

    @Test("The settings window draws its pages")
    func settingsView() async throws {
        let appState = AppState()
        appState.settings.general.simpleMode = false
        let navigation = appState.navigationState
        let view = SettingsView(appState: appState, navigationState: navigation, generalSettings: appState.settings.general)
        let render = OffscreenRender(view.environment(appState).frame(width: 1000, height: 800), size: CGSize(width: 1000, height: 800))
        let general = try await drawnPixels(render)

        navigation.settingsNavigationIdentifier = .about
        await expectRedraw(render, from: general, "another page draws differently")
    }
}

/// Back and forward through the pages visited in the settings window.
@MainActor
@Suite("Settings page history", .serialized, .scratchDefaults)
struct SettingsPaneHistoryTests {
    @Test("Going back and forward walks the visited pages and moving on clears forward")
    func history() {
        let navigation = AppNavigationState()
        let history = SettingsPaneHistory()
        navigation.settingsNavigationIdentifier = .general

        history.record(leaving: .general)
        navigation.settingsNavigationIdentifier = .about
        history.record(leaving: .about)
        navigation.settingsNavigationIdentifier = .privacy
        #expect(history.back == [.general, .about])

        history.goBack(from: .privacy, navigationState: navigation)
        #expect(navigation.settingsNavigationIdentifier == .about)
        #expect(history.forward == [.privacy])
        #expect(history.back == [.general])

        history.goForward(from: .about, navigationState: navigation)
        #expect(navigation.settingsNavigationIdentifier == .privacy)
        #expect(history.forward.isEmpty)

        history.goBack(from: .privacy, navigationState: navigation)
        history.record(leaving: .about)
        #expect(history.forward.isEmpty, "a new visit drops the forward list")
    }

    @Test("History keeps the last fifty pages and ignores moves with nowhere to go")
    func historyBounds() {
        let navigation = AppNavigationState()
        let history = SettingsPaneHistory()
        history.goBack(from: .general, navigationState: navigation)
        history.goForward(from: .general, navigationState: navigation)
        #expect(history.back.isEmpty)
        #expect(history.forward.isEmpty)
        for _ in 0 ..< 60 {
            history.record(leaving: .about)
        }
        #expect(history.back.count == 50)
    }
}
