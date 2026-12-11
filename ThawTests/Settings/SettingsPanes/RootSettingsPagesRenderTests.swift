//
//  RootSettingsPagesRenderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw
import ThawModuleKit
import ThawUI

/// Pages and sections directly under SettingsPanes, drawn off screen against an AppState
/// that is never started. Modules come from a fake system, so no module app is launched,
/// and nothing here asks for a permission, reads the screen or changes the menu bar.
@MainActor
@Suite("Settings root pages rendering", .serialized, .scratchDefaults)
struct RootSettingsPagesRenderTests {
    private static let size = CGSize(width: 760, height: 1800)

    private typealias Page = OffscreenRender<AnyView>

    private func page(_ view: some View, appState: AppState) -> Page {
        Page(settingsPage: view, appState: appState, size: Self.size)
    }

    // MARK: Triggers

    @Test("Triggers shows its module row, and the icon-change list once the module is on")
    func triggersPane() async {
        let off = AppState()
        let offPage = page(TriggersSettingsPane(), appState: off)
        let offTexts = await offPage.texts(once: "When an app runs")
        #expect(offTexts.contains { $0.contains("Not installed") }, "no module is installed in the test host")
        #expect(!offTexts.contains { $0.contains("Hide an item first") })

        Defaults.set([ModuleIdentifier.triggers.rawValue], forKey: .enabledModules)
        let on = AppState()
        let onPage = page(TriggersSettingsPane(), appState: on)
        let onTexts = await onPage.texts(once: "Hide an item first")
        #expect(onTexts.contains { $0.contains("Hide an item first") })
    }

    // MARK: Modules

    /// A module host over a fake system, the one the ModuleHost tests use.
    private func moduleHost(_ system: ModuleHostTests.FakeSystem) -> ModuleHost {
        let host = ModuleHost(environment: system.environment())
        host.refresh()
        return host
    }

    @Test(
        "Modules shows each module with why it can't run, and its switches start and stop it",
        arguments: [ModulesSettingsPane.Layout.grid, .list]
    )
    func modulesPane(layout: ModulesSettingsPane.Layout) async throws {
        let appState = AppState()
        let system = ModuleHostTests.FakeSystem()
        system.savedEnabled = ["triggers"]
        let triggers = system.addModule("triggers")
        _ = system.addModule("widgets", team: "OTHER")
        _ = system.addModule("automation", minimumAPIVersion: 99)
        let host = moduleHost(system)
        let profiles = ProfilesFeature()
        let page = page(ModulesSettingsPane(moduleHost: host, profiles: profiles, layout: layout), appState: appState)

        let texts = await page.texts(once: "Not signed by")
        #expect(texts.contains { $0.contains("Switches saved layouts") }, "Profiles comes first")
        #expect(texts.contains { $0.contains("Needs a newer version") })
        #expect(texts.contains { $0.contains("Shows chosen menu bar items") })

        try page.press("Open…")
        await page.settle { system.windowsShown == [triggers] }
        #expect(system.windowsShown == [triggers], "Open launches the module with its window")

        let switches = page.elements().filter { OffscreenAccessibility.role(of: $0) == .checkBox }
        #expect(switches.count == 4, "one switch per module")
        // Offscreen, a switch in a grouped form ignores an accessibility press, so only the grid presses one.
        guard layout == .grid else { return }
        let wasOn = profiles.isOn
        OffscreenAccessibility.press(try #require(page.elements(role: .checkBox, label: "Profiles").first))
        await page.settle { profiles.isOn != wasOn }
        #expect(profiles.isOn != wasOn, "the Profiles switch turns Profiles on or off")
        profiles.isOn = wasOn
    }

    @Test("Each module state has its own summary")
    func moduleSummaries() {
        #expect(ModulesSettingsPane.summary(for: "widgets", state: .gaveUp).contains("kept quitting"))
        #expect(ModulesSettingsPane.summary(for: "widgets", state: .launchFailed).contains("Couldn't start"))
        #expect(ModulesSettingsPane.summary(for: "automation", state: .idle).contains("scripts"))
        #expect(ModulesSettingsPane.summary(for: "widgets", state: .running(1)).contains("battery"))
        #expect(ModulesSettingsPane.summary(for: "unknown", state: .stopped).isEmpty)
    }

    @Test("A module switch saves the choice and launches the module")
    func moduleControls() async throws {
        let appState = AppState()
        let system = ModuleHostTests.FakeSystem()
        system.savedEnabled = []
        let widgets = system.addModule("widgets")
        let host = moduleHost(system)
        let page = page(ModuleControls(moduleHost: host, identifier: "widgets", name: "Widgets"), appState: appState)
        await page.settle { page.elements().contains { OffscreenAccessibility.role(of: $0) == .checkBox } }
        #expect(page.elements(role: .button, label: "Open…").isEmpty, "a module that is off has no Open button")

        let toggle = try #require(page.elements().first { OffscreenAccessibility.role(of: $0) == .checkBox })
        OffscreenAccessibility.press(toggle)
        await page.settle { system.launched == [widgets] }
        #expect(host.isEnabled("widgets"))
        #expect(system.savedEnabled == ["widgets"])
        #expect(system.launched == [widgets])
    }

    // MARK: Simple Mode

    @Test("Simple Mode draws its settings, the Accessibility warning, and the section shortcut")
    func simpleModePane() async {
        let appState = AppState()
        let general = appState.settings.general
        general.simpleModeShowsPreview = false
        appState.settings.layout.enableAlwaysHiddenSection = true
        appState.settings.visibility.showAlwaysHiddenOnIconDoubleClick = true
        let page = page(
            SimpleModeSettingsPane(itemManager: appState.itemManager, updatesManager: appState.updatesManager, settings: general),
            appState: appState
        )
        let texts = await page.texts(once: "Item arrangement")
        #expect(texts.contains { $0.contains("Sections preview") })
        #expect(texts.contains { $0.contains("double-click") }, "Always Hidden names the double-click while it works")
        if !appState.permissions.accessibility.hasPermission {
            #expect(texts.contains { $0.contains("Accessibility is off") })
        }

        appState.settings.visibility.showAlwaysHiddenOnIconDoubleClick = false
        await page.settle { !page.texts().contains { $0.contains("double-click") } }
        #expect(page.texts().contains { $0.contains("stay hidden when you show hidden items") })
    }

    // MARK: Other apps

    @Test("Allowed apps lists each app in a table, and Remove takes the selected one off")
    func otherAppsRows() async throws {
        Defaults.set(["com.example.allowed"], forKey: .settingsURIWhitelist)
        Defaults.set(true, forKey: .settingsURIEnabled)
        let appState = AppState()
        let privacy = appState.settings.privacy
        privacy.isSettingsURIEnabled = true
        let page = page(ThawForm { OtherAppsSection(settings: privacy) }, appState: appState)
        await page.settle { !page.elements(role: .button, label: "Choose App…").isEmpty }
        #expect(!page.elements(role: .button, label: "Choose App…").isEmpty)

        let remove = try #require(page.elements(role: .button, label: "Remove").first as? NSAccessibilityProtocol)
        #expect(!remove.isAccessibilityEnabled(), "nothing to remove until a row is selected")
        try #require(page.views(NSTableView.self).first).selectRowIndexes([0], byExtendingSelection: false)
        try page.press("Remove")
        await page.settle { privacy.whitelistedApps.isEmpty }
        #expect(privacy.whitelistedApps.isEmpty)

        privacy.isSettingsURIEnabled = false
        await page.settle { page.elements(role: .button, label: "Choose App…").isEmpty }
        #expect(page.elements(role: .button, label: "Choose App…").isEmpty, "the list hides while links are off")
    }

    // MARK: Move inspector

    @Test("The move inspector lists recorded moves and says when the saved layout was refused")
    func moveInspector() async {
        let appState = AppState()
        let monitor = appState.itemManager.moveMonitor
        let page = page(ThawForm { MoveInspectorSection() }, appState: appState)
        _ = await page.texts(once: "saved menu bar layout")
        #expect(!page.texts().contains { $0.contains("This session") }, "no counters before a move")

        monitor.recordStoreMove(item: "Example Item", destination: "Hidden, after Clock", satisfied: true)
        monitor.recordStoreMove(item: "Other Item", destination: "Visible", satisfied: false)
        monitor.recordStoreUnavailable()
        let texts = await page.texts(once: "Example Item")
        #expect(texts.contains { $0.contains("Other Item") })
        #expect(texts.contains { $0.contains("This session") })
        #expect(texts.contains { $0.contains("refused access") })
    }

    // MARK: Capture inspector

    @Test("The capture inspector says what it reads, and shows no frame until a capture is asked for")
    func captureInspector() async throws {
        let appState = AppState()
        let page = page(ThawForm { CaptureInspectorSection() }, appState: appState)
        let texts = await page.texts(once: "Crop regions are the exact pixels")
        // One of the two, as the grant reads when the view draws. Not read again here: the Layout
        // suite holds the cached answer at false for a moment, and the suites run side by side.
        let withGrant = texts.contains { $0.contains("band at the top of the display") }
        let withoutGrant = texts.contains { $0.contains("is capturing nothing") }
        #expect(withGrant != withoutGrant, "says what it reads, or that it reads nothing")
        #expect(!page.elements(role: .button, label: "Capture Now").isEmpty)
        #expect(!texts.contains { $0.contains("Your menu bar") }, "no frame before Capture Now")
        #expect(!texts.contains { $0.contains("Nothing was captured") })
        // The switch is the label of a LabeledContent: its words come through as text beside an unnamed checkbox.
        #expect(texts.contains("Show crop regions"))
        #expect(page.elements().contains { OffscreenAccessibility.role(of: $0) == .checkBox }, "the crop-regions switch")
    }

    // MARK: Spaces

    /// What the hiding picker shows, as VoiceOver reads it.
    private func hidingChoice(on page: Page) -> String? {
        page.elements(role: .popUpButton, label: "Hide the menu bar").first
            .flatMap { OffscreenAccessibility.string("accessibilityValue", of: $0) }
    }

    @Test("The hiding picker shows the one choice the two overrides make")
    func menuBarHidingSection() async {
        let appState = AppState()
        // Every Space wins when both overrides are on, since it covers this one.
        let cases: [(inSpace: Bool, everywhere: Bool, shown: String)] = [
            (false, false, "Never"),
            (true, false, "In this Space"),
            (false, true, "In every Space"),
            (true, true, "In every Space"),
        ]
        for (inSpace, everywhere, shown) in cases {
            // Constant bindings: nothing is chosen, so nothing is sent to macOS.
            let page = page(
                ThawForm {
                    MenuBarHidingSection(spaceID: 42, isHiddenInSpace: .constant(inSpace), isHiddenEverywhere: .constant(everywhere))
                },
                appState: appState
            )
            await page.settle { hidingChoice(on: page) != nil }
            #expect(hidingChoice(on: page) == shown, "in this Space \(inSpace), everywhere \(everywhere)")
        }
    }

    @Test("Spaces draws the indicator switch, and the per-Space controls only where macOS has them", arguments: [UInt64(0), 42])
    func spacesControls(spaceID: UInt64) async {
        let appState = AppState()
        // Stored without sending anything: the controls start from what Thaw saved.
        appState.spaceMenuBarKeeper.recordHiddenEverywhere(true)
        let page = page(ThawForm { SpacesControlsContent(activeSpaceID: spaceID) }, appState: appState)
        let texts = await page.texts(once: "Show the current Space in the menu bar")
        #expect(texts.contains { $0.contains("Show the current Space in the menu bar") })

        // Only reads the controls: a switch, the slider or Reset would change the real menu bar.
        guard MenuBarPresentationProvider.forSettings.isSupported else {
            #expect(texts.contains { $0.contains("Per-Space menu bar control is not available") })
            #expect(page.elements(role: .popUpButton, label: "Hide the menu bar").isEmpty)
            return
        }
        #expect(!texts.contains { $0.contains("is not available") })
        #expect(texts.contains { $0.contains("applies these again when it starts") })
        #expect(!page.elements(role: .button, label: "Reset This Space").isEmpty)
        #expect(
            texts.contains { $0.contains("can't tell which Space is showing right now") } == (spaceID == 0),
            "This Space turns itself off only while the Space is unknown"
        )
        await page.settle { hidingChoice(on: page) == "In every Space" }
        #expect(hidingChoice(on: page) == "In every Space", "the picker starts from the stored choice")
    }

    // MARK: Folded menu bar

    /// Seeds the item list, so the bars draw what is there and never preload from the live bar.
    private func seedItems(_ appState: AppState) {
        appState.itemManager.itemCache[.visible] = [MenuBarItem.fixture("Visible", x: 300)]
        appState.itemManager.itemCache[.hidden] = [MenuBarItem.fixture("Hidden", x: 200)]
        appState.itemManager.itemCache[.alwaysHidden] = [MenuBarItem.fixture("Always", x: 100)]
    }

    @Test("The folded bar names each section, with a sort menu, and marks the one a drag hovers")
    func foldedMenuBar() async throws {
        let appState = AppState()
        seedItems(appState)
        let page = page(FoldedMenuBar(itemManager: appState.itemManager), appState: appState)
        await page.settle { page.texts().contains { $0 == "Hidden" } }
        #expect(page.texts().contains { $0 == "Visible" } && page.texts().contains { $0 == "Hidden" })
        let sortMenus = page.elements().filter { [.menuButton, .popUpButton].contains(OffscreenAccessibility.role(of: $0)) }
        #expect(sortMenus.count >= 2, "each section has a sort menu")

        let before = try page.pixels()
        NotificationCenter.default.post(name: .layoutBarDragTargetChanged, object: nil, userInfo: ["section": MenuBarSection.Name.hidden.rawValue, "active": true])
        let washed = await page.pixels { $0 != before }
        #expect(washed != nil, "the hovered section's name gets its wash")
        NotificationCenter.default.post(name: .layoutBarDragTargetChanged, object: nil, userInfo: ["section": "unknown"])
        NotificationCenter.default.post(name: .layoutBarDragTargetChanged, object: nil, userInfo: ["section": MenuBarSection.Name.hidden.rawValue, "active": false])
        let cleared = await page.pixels { $0 == before }
        #expect(cleared != nil, "the wash goes when the drag leaves")
    }

    @Test("Simple Mode's preview draws the sections it shows")
    func simpleModePreview() async {
        let appState = AppState()
        seedItems(appState)
        let general = appState.settings.general
        general.simpleModeShowsPreview = true
        let page = page(
            SimpleModeSettingsPane(itemManager: appState.itemManager, updatesManager: appState.updatesManager, settings: general),
            appState: appState
        )
        let texts = await page.texts(once: "Item arrangement")
        let showsBars = texts.contains { $0 == "Visible" }
        let showsAutoHideWarning = texts.contains { $0.contains("set to hide itself") }
        #expect(showsBars || showsAutoHideWarning, "the preview, or why there is none")
    }
}
