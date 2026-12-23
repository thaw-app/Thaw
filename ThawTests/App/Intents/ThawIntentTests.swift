//
//  ThawIntentTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppIntents
import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

/// Runs body with the intents reading the given app state instead of the live one.
@MainActor
private func withIntentAppState<T>(_ appState: AppState?, _ body: () async throws -> T) async rethrows -> T {
    let previous = IntentAppState.provider
    IntentAppState.provider = { appState }
    defer { IntentAppState.provider = previous }
    return try await body()
}

/// The intents run against an AppState that was never set up, so nothing they do reaches the real menu bar.
@MainActor
@Suite("App Intents", .serialized, .scratchDefaults)
struct ThawIntentTests {
    @Test("The provider reads the live app state by default")
    func defaultProviderIsLive() {
        #expect(thawAppState() === LiveApp.appState)
    }

    @Test("Every intent that needs Thaw reports it is not ready when there is no app state")
    func notReadyWithoutAppState() async {
        await withIntentAppState(nil) {
            await #expect(throws: ThawIntentError.self) { try await HiddenMenuBarItemsSnippet().perform() }
            await #expect(throws: ThawIntentError.self) {
                try await RevealMenuBarItemIntent(itemIdentifier: "x").perform()
            }
            await #expect(throws: ThawIntentError.self) { try await RevealHiddenSectionIntent().perform() }
            await #expect(throws: ThawIntentError.self) { try await ConcealHiddenSectionIntent().perform() }
            var activate = ActivateMenuBarItemIntent()
            activate.item = MenuBarItemEntity(id: "x", name: "X")
            await #expect(throws: ThawIntentError.self) { try await activate.perform() }
            var apply = ApplyProfileIntent()
            apply.profile = ProfileEntity(id: UUID().uuidString, name: "Work")
            await #expect(throws: ThawIntentError.self) { try await apply.perform() }
            await #expect(throws: ThawIntentError.appNotReady) { try await SetZenModeIntent(isOn: true).perform() }
            await #expect(throws: ThawIntentError.appNotReady) { try await SearchMenuBarItemsIntent().perform() }
            await #expect(throws: ThawIntentError.appNotReady) { try await ToggleThawBarIntent().perform() }
            await #expect(throws: ThawIntentError.appNotReady) { try await GetActiveProfileIntent().perform() }
        }
    }

    @Test("Setting Zen Mode gives the same state however often it runs", arguments: [true, false])
    func setZenMode(isOn: Bool) async throws {
        let appState = AppState()
        try await withIntentAppState(appState) {
            for _ in 0 ..< 2 {
                _ = try await SetZenModeIntent(isOn: isOn).perform()
                #expect(appState.menuBarManager.isZenModeActive == isOn)
            }
        }
    }

    @Test("Zen Mode turned on by a recording stays on after the action asked for it")
    func setZenModeTakesOver() async throws {
        let appState = AppState()
        let manager = appState.menuBarManager
        manager.setAutomaticZenMode(.camera, reason: .recording)
        try await withIntentAppState(appState) {
            _ = try await SetZenModeIntent(isOn: true).perform()
        }
        manager.setAutomaticZenMode(nil, reason: .recording)
        #expect(manager.isZenModeActive)
    }

    @Test("Search reports it is not ready while the menu bar manager isn't set up")
    func searchBeforeSetup() async {
        await withIntentAppState(AppState()) {
            await #expect(throws: ThawIntentError.appNotReady) { try await SearchMenuBarItemsIntent().perform() }
        }
    }

    @Test("The Thaw Bar action switches it for the active display, and back")
    func toggleThawBar() async throws {
        let appState = AppState()
        let display = try #require(Bridging.getActiveMenuBarDisplayUUID())
        let usesBar = { appState.settings.displaySettings.configuration(forUUID: display).useThawBar }
        let before = usesBar()
        try await withIntentAppState(appState) {
            _ = try await ToggleThawBarIntent().perform()
            #expect(usesBar() != before)
            _ = try await ToggleThawBarIntent().perform()
        }
        #expect(usesBar() == before)
    }

    @Test("The active profile is returned by name, nothing when none is, and an error when profiles are off")
    func activeProfile() async throws {
        let directory = try ProfileTestDirectory.make(seeding: [])
        defer { try? FileManager.default.removeItem(at: directory) }
        let (appState, id) = try appStateWithSavedProfile(named: "Work", in: directory)

        try await withIntentAppState(appState) {
            appState.profileManager.activeProfileID = nil
            let none = try await GetActiveProfileIntent().perform().value ?? nil
            #expect(none?.id == nil)
            appState.profileManager.activeProfileID = id
            let active = try await GetActiveProfileIntent().perform().value ?? nil
            #expect(active?.id == id.uuidString)
            #expect(active?.name == "Work")
            appState.profilesFeature.isOn = false
            await #expect(throws: ThawIntentError.profilesOff) { try await GetActiveProfileIntent().perform() }
        }
    }

    @Test("The toggle intents finish quietly when Thaw has not launched yet")
    func togglesWithoutAppState() async throws {
        try await withIntentAppState(nil) {
            _ = try await ToggleHiddenSectionIntent().perform()
            _ = try await ToggleAlwaysHiddenSectionIntent().perform()
            _ = try await ToggleSwapIntent().perform()
            _ = try await ToggleZenModeIntent().perform()
            _ = try await ToggleApplicationMenusIntent().perform()
        }
    }

    @Test("A profile id that is not a UUID is reported as a missing profile")
    func malformedProfileID() async {
        let appState = AppState()
        await withIntentAppState(appState) {
            var intent = ApplyProfileIntent()
            intent.profile = ProfileEntity(id: "not-a-uuid", name: "Old")
            do {
                _ = try await intent.perform()
                Issue.record("Expected the intent to throw")
            } catch let error as ThawIntentError {
                #expect(error == .profileNotFound)
            } catch {
                Issue.record("Unexpected error \(error)")
            }
        }
    }

    @Test("Applying a profile whose arrangement could not run reports that, not success")
    func applyWithoutLayoutEngine() async throws {
        let directory = try ProfileTestDirectory.make(seeding: [])
        defer { try? FileManager.default.removeItem(at: directory) }
        let (appState, id) = try appStateWithSavedProfile(named: "Work", in: directory)

        await withIntentAppState(appState) {
            var intent = ApplyProfileIntent()
            intent.profile = ProfileEntity(id: id.uuidString, name: "Work")
            await #expect(throws: ThawIntentError.layoutDidNotRun) { try await intent.perform() }
        }
        #expect(appState.profileManager.activeProfileID == id, "its settings were still applied")
    }

    @Test("With profiles switched off, applying one says so and applies nothing")
    func applyWhileProfilesAreOff() async {
        let appState = AppState()
        appState.profilesFeature.isOn = false
        let generation = appState.profileManager.layoutGeneration
        await withIntentAppState(appState) {
            var intent = ApplyProfileIntent()
            intent.profile = ProfileEntity(id: UUID().uuidString, name: "Work")
            await #expect(throws: ThawIntentError.profilesOff) { try await intent.perform() }
        }
        #expect(appState.profileManager.layoutGeneration == generation)
    }

    @Test("The errors explain themselves to the user")
    func errorMessages() {
        #expect(String(localized: ThawIntentError.appNotReady.localizedStringResource).contains("isn't running"))
        #expect(String(localized: ThawIntentError.profileNotFound.localizedStringResource).contains("no longer exists"))
        #expect(String(localized: ThawIntentError.profilesOff.localizedStringResource).contains("Profiles are off"))
        #expect(String(localized: ThawIntentError.layoutDidNotRun.localizedStringResource).contains("arrangement was not"))
    }

    @Test("Revealing the hidden section keeps hover from closing it again")
    func revealDisablesHover() async throws {
        let appState = AppState()
        appState.menuBarManager.showOnHoverAllowed = true
        try await withIntentAppState(appState) {
            _ = try await RevealHiddenSectionIntent().perform()
        }
        #expect(!appState.menuBarManager.showOnHoverAllowed)
    }

    @Test("Hiding the section and revealing one item leave hover alone when nothing is set up")
    func concealAndRevealItem() async throws {
        let appState = AppState()
        try await withIntentAppState(appState) {
            _ = try await ConcealHiddenSectionIntent().perform()
            _ = try await RevealMenuBarItemIntent(itemIdentifier: "com.example.item").perform()
        }
        #expect(appState.menuBarManager.showOnHoverAllowed)
        #expect(!appState.menuBarManager.sectionController.isOperational)
    }

    @Test("Toggling the hidden section without a running engine leaves hover reveal on")
    func toggleHiddenWithoutEngine() async throws {
        let appState = AppState()
        try await withIntentAppState(appState) {
            _ = try await ToggleHiddenSectionIntent().perform()
            _ = try await ToggleAlwaysHiddenSectionIntent().perform()
            _ = try await ToggleApplicationMenusIntent().perform()
        }
        #expect(appState.menuBarManager.showOnHoverAllowed)
        #expect(!appState.menuBarManager.applicationMenuHider.isHidingApplicationMenus)
    }

    @Test("Opening an item the app does not know is a no-op")
    func activateUnknownItem() async throws {
        let appState = AppState()
        try await withIntentAppState(appState) {
            var intent = ActivateMenuBarItemIntent()
            intent.item = MenuBarItemEntity(id: "missing", name: "Missing")
            _ = try await intent.perform()
        }
        #expect(appState.itemManager.managedItems.isEmpty)
    }

    @Test("The item query lists nothing before launch or when no items are managed")
    func itemQuery() async throws {
        let query = MenuBarItemEntityQuery()
        let beforeLaunch = try await withIntentAppState(nil) {
            try await query.suggestedEntities()
        }
        #expect(beforeLaunch.isEmpty)
        let (suggested, matched) = try await withIntentAppState(AppState()) {
            try await (query.suggestedEntities(), query.entities(for: ["a", "b"]))
        }
        #expect(suggested.isEmpty)
        #expect(matched.isEmpty)
    }

    @Test("The snippet builds from an empty hidden section")
    func snippetWithNoItems() async throws {
        try await withIntentAppState(AppState()) {
            _ = try await HiddenMenuBarItemsSnippet().perform()
            _ = try await ShowHiddenItemsIntent().perform()
        }
    }

    @Test("Glyph widths stay between the icon height and the row budget")
    func glyphWidthClamp() {
        #expect(HiddenMenuBarItemsSnippetView.clampedGlyphWidth(4) == 18)
        #expect(HiddenMenuBarItemsSnippetView.clampedGlyphWidth(30) == 30)
        #expect(HiddenMenuBarItemsSnippetView.clampedGlyphWidth(400) == 60)
    }

    @Test("The snippet view draws rows, the overflow line and the empty state")
    func snippetViewRenders() throws {
        let rows = [
            HiddenMenuBarItemRow(id: "a", name: "Wi-Fi", glyph: Image(systemName: "wifi"), glyphWidth: 18),
            HiddenMenuBarItemRow(id: "b", name: "Battery", glyph: nil, glyphWidth: 24),
        ]
        let full = OffscreenRender(
            HiddenMenuBarItemsSnippetView(rows: rows, overflowCount: 3, canRevealIndividually: true),
            size: CGSize(width: 360, height: 240)
        )
        let empty = OffscreenRender(
            HiddenMenuBarItemsSnippetView(rows: [], overflowCount: 0, canRevealIndividually: false),
            size: CGSize(width: 360, height: 240)
        )
        #expect(full.host.fittingSize.height > empty.host.fittingSize.height)
        #expect(try full.pixels() != empty.pixels())
    }

    @Test("The entities show their names")
    func entityRepresentation() {
        let entity = MenuBarItemEntity(id: "id", name: "Clock")
        #expect(String(localized: entity.displayRepresentation.title) == "Clock")
    }

    @Test("Thaw publishes eight App Shortcuts")
    func shortcutsList() {
        #expect(ThawShortcuts.appShortcuts.count == 8)
        #expect(ThawShortcuts.shortcutTileColor == .blue)
    }

    @Test("Only the entry point is discoverable; the snippet buttons stay hidden")
    func discoverability() {
        #expect(!RevealMenuBarItemIntent.isDiscoverable)
        #expect(!RevealHiddenSectionIntent.isDiscoverable)
        #expect(!ConcealHiddenSectionIntent.isDiscoverable)
        #expect(RevealMenuBarItemIntent(itemIdentifier: "abc").itemIdentifier == "abc")
    }
}
