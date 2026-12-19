//
//  DisplayOverviewSectionTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

/// The Displays page drawn off screen with two saved displays that are not connected, Studio
/// selected, so the overview and its actions show whatever this Mac has.
@MainActor
@Suite("Displays page overview", .serialized, .scratchDefaults)
struct DisplayOverviewSectionTests {
    private static let size = CGSize(width: 760, height: 2400)
    private static let studio = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
    private static let desk = "11111111-2222-3333-4444-555555555555"

    private typealias Page = OffscreenRender<AnyView>

    private func withPage(
        simpleMode: Bool = false,
        _ body: (AppState, DisplaySettingsManager, Page) async throws -> Void
    ) async throws {
        let directory = try ProfileTestDirectory.make(seeding: [])
        defer { try? FileManager.default.removeItem(at: directory) }
        let appState = ProfileManager.$directoryOverride.withValue(directory) { AppState() }
        let settings = appState.settings.displaySettings
        appState.spacingManager.spacingApplyMode = .writeOnly
        settings.spacingApplyMode = .writeOnly
        settings.knownDisplays[Self.studio] = KnownDisplay(name: "Studio", hasNotch: false)
        settings.knownDisplays[Self.desk] = KnownDisplay(name: "Desk", hasNotch: false)
        settings.configurations[Self.studio] = DisplayThawBarConfiguration.defaultConfiguration.withItemSpacingOffset(4)
        settings.configurations[Self.desk] = DisplayThawBarConfiguration.defaultConfiguration.withUseThawBar(true).withGridColumns(4)
        let page = OffscreenRender(
            settingsPage: DisplaySettingsPane(displaySettings: settings, selectedDisplayID: Self.studio)
                .environment(\.settingsSimpleMode, simpleMode),
            appState: appState,
            size: Self.size
        )
        await page.settle { (try? page.pixels())?.contains { $0 != 0 } == true }
        try await body(appState, settings, page)
    }

    private func row(_ title: String, in page: Page) -> NSObject? {
        page.elements(role: .button, label: title).first
    }

    private func value(of element: NSObject?) -> String? {
        element.flatMap { OffscreenAccessibility.string("accessibilityValue", of: $0) }
    }

    @Test("The overview reads the selected display's values, says it isn't connected, and offers Copy and Compare")
    func overviewOfSelectedDisplay() async throws {
        try await withPage { _, _, page in
            await page.settle { row("Menu bar item spacing", in: page) != nil }
            #expect(value(of: row("Menu bar item spacing", in: page)) == "4")
            #expect(value(of: row("Where hidden items appear", in: page)) == "In the menu bar")
            #expect(value(of: row("Menu bar look", in: page)) == "From Appearance")
            #expect(row("Switches to profile", in: page) == nil, "no profile names Studio")
            #expect(page.texts().contains("Not connected. Its settings apply when it connects again."))
            #expect(!page.elements(role: .button, label: "Compare…").isEmpty)
            // A menu's title isn't in the off-screen accessibility tree, so the menu is found by its help.
            let copyMenu = {
                page.elements().filter {
                    OffscreenAccessibility.role(of: $0) == .menuButton
                        && OffscreenAccessibility.string("accessibilityHelp", of: $0) == "Copy another display’s settings onto Studio"
                }
            }
            await page.settle { !copyMenu().isEmpty }
            #expect(copyMenu().count == 1, "Desk is set differently, so there is something to copy")
        }
    }

    @Test("A row opens the page that sets it, on this display")
    func rowOpensItsPage() async throws {
        try await withPage { appState, _, page in
            await page.settle { row("Where hidden items appear", in: page) != nil }
            try page.press("Where hidden items appear")
            let navigation = appState.navigationState
            #expect(navigation.settingsNavigationIdentifier == .visibility)
            #expect(navigation.requestedSettingsRow == "displays.useThawBar")
            #expect(navigation.requestedSettingsSelection == .display(Self.studio))
        }
    }

    @Test("Simple Mode leaves the overview out")
    func simpleModeLeavesItOut() async throws {
        try await withPage(simpleMode: true) { _, _, page in
            await page.settle { !page.texts().isEmpty }
            #expect(row("Where hidden items appear", in: page) == nil)
            #expect(page.elements(role: .button, label: "Compare…").isEmpty)
        }
    }

    private func compareSheet(_ settings: DisplaySettingsManager) -> OffscreenRender<some View> {
        // Only the two saved displays, so the sheet never compares this Mac's own.
        let saved = settings.displays.filter { [Self.studio, Self.desk].contains($0.id) }
        return OffscreenRender(
            DisplayCompareSheet(
                displays: saved,
                firstID: Self.studio,
                settings: DisplaySetting.allCases,
                configuration: { settings.configuration(forUUID: $0) },
                profileName: { _ in nil }
            )
            .frame(width: 560, height: 520),
            size: CGSize(width: 560, height: 520)
        )
    }

    /// Every label and value the sheet shows, as VoiceOver reads them.
    private func words(_ sheet: OffscreenRender<some View>) -> [String] {
        sheet.elements()
            .flatMap { [OffscreenAccessibility.label(of: $0), OffscreenAccessibility.string("accessibilityValue", of: $0)] }
            .compactMap(\.self)
    }

    @Test("Compare lists only what differs between two displays, and says so when nothing does")
    func compare() async throws {
        try await withPage { _, settings, _ in
            let sheet = compareSheet(settings)
            await sheet.settle { words(sheet).contains { $0.hasSuffix("grid columns") } }
            let shown = words(sheet)
            #expect(shown.contains("Menu bar item spacing"))
            #expect(shown.contains("Studio: 4"))
            #expect(shown.contains("Desk: Default"))
            #expect(!shown.contains { $0.hasSuffix("item size") }, "a setting both displays share is left out")

            settings.configurations[Self.desk] = settings.configuration(forUUID: Self.studio)
            let same = compareSheet(settings)
            await same.settle { words(same).contains("These displays have the same settings.") }
            #expect(words(same).contains("These displays have the same settings."))
        }
    }
}

/// The pages an overview row opens, drawn off screen with a selection already requested.
@MainActor
@Suite("Pages opened from the Displays overview", .serialized, .scratchDefaults)
struct DisplayOverviewDestinationTests {
    private static let size = CGSize(width: 760, height: 1600)
    private static let desk = "11111111-2222-3333-4444-555555555555"

    private func pickerValues(in page: OffscreenRender<AnyView>) -> [String] {
        page.elements()
            .filter { OffscreenAccessibility.role(of: $0) == .popUpButton }
            .compactMap { OffscreenAccessibility.string("accessibilityValue", of: $0) }
    }

    @Test("The Thaw Bar page opens on the display asked for, and leaves a profile request for Profiles")
    func thawBarTakesItsDisplay() async {
        let appState = AppState()
        let settings = appState.settings.displaySettings
        settings.knownDisplays[Self.desk] = KnownDisplay(name: "Desk", hasNotch: false)
        let navigation = appState.navigationState
        navigation.requestedSettingsSelection = .display(Self.desk)
        let page = OffscreenRender(settingsPage: ThawBarSettingsPane(displaySettings: settings), appState: appState, size: Self.size)
        await page.settle { navigation.requestedSettingsSelection == nil && pickerValues(in: page).contains("Desk") }
        #expect(navigation.requestedSettingsSelection == nil)
        #expect(pickerValues(in: page).contains("Desk"))

        let profile = UUID()
        navigation.requestedSettingsSelection = .profile(profile)
        // Drawn once more, so the page has seen the request it must leave alone.
        _ = try? page.pixels()
        #expect(navigation.requestedSettingsSelection == .profile(profile))
    }

    @Test("Profiles opens on the profile asked for")
    func profilesTakeTheirProfile() async throws {
        let directory = try ProfileTestDirectory.make(seeding: ["Work", "Home"])
        defer { try? FileManager.default.removeItem(at: directory) }
        let manager = ProfileManager(profilesDirectory: directory)
        let work = try #require(manager.profiles.first { $0.name == "Work" })
        let home = try #require(manager.profiles.first { $0.name == "Home" })
        manager.activeProfileID = work.id
        manager.setAssociatedDisplay(uuid: Self.desk, displayName: "Desk", forProfileID: home.id)
        let appState = AppState()
        appState.settings.displaySettings.knownDisplays[Self.desk] = KnownDisplay(name: "Desk", hasNotch: false)
        let navigation = appState.navigationState
        navigation.requestedSettingsSelection = .profile(home.id)
        let page = OffscreenRender(settingsPage: ProfileSettingsPane(profileManager: manager), appState: appState, size: Self.size)
        await page.settle { navigation.requestedSettingsSelection == nil && pickerValues(in: page).contains { $0.hasPrefix("Desk") } }
        #expect(navigation.requestedSettingsSelection == nil)
        #expect(pickerValues(in: page).contains { $0.hasPrefix("Desk") }, "Home's switches show, with its display")
    }
}
