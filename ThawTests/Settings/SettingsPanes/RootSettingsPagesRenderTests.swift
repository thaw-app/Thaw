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
import ThawCapture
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
        let page = page(
            ModulesSettingsPane(moduleHost: host, profiles: profiles, layout: layout, readModuleRules: { AutomationModuleRules() }),
            appState: appState
        )

        let texts = await page.texts(once: "Not signed by")
        #expect(texts.contains { $0.contains("Switches saved layouts") }, "Profiles comes first")
        #expect(texts.contains { $0.contains("Needs a newer version") })
        #expect(texts.contains { $0.contains("Shows chosen menu bar items") })
        #expect(texts.contains("What runs on its own"), "the overview heads the page")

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

    @Test("Simple Mode's Layout has no help on how hiding works, keeps its options, and leaves out groups and spacers")
    func simpleModeLayout() async {
        let appState = AppState()
        seedItems(appState)
        let page = page(
            MenuBarLayoutSettingsPane(itemManager: appState.itemManager)
                .environment(\.settingsSimpleMode, true),
            appState: appState
        )
        let texts = await page.texts(once: "Item arrangement")
        #expect(!texts.contains { $0.contains("Drag icons from") })
        #expect(texts.contains { $0 == "Hiding" })
        #expect(texts.contains { $0 == "Section divider style" })
        #expect(!texts.contains { $0 == "Groups" })
        #expect(!texts.contains { $0 == "Spacers" })
        if !appState.permissions.accessibility.hasPermission {
            #expect(texts.contains { $0.contains("Accessibility is off") })
        }
    }

    @Test(
        "Switching to Simple Mode takes a page's extras off, leaves the rows beside them and rewords what pointed at an extra",
        arguments: SimpleModeSample.allCases
    )
    func simpleModeSample(_ sample: SimpleModeSample) async {
        // Widgets on, so Privacy shows its note about the widget icon.
        Defaults.set([ModuleIdentifier.widgets.rawValue], forKey: .enabledModules)
        let appState = AppState()
        let settings = appState.settings
        settings.general.simpleMode = false
        settings.layout.enableAlwaysHiddenSection = true
        settings.tools.enableDiagnosticLogging = true
        settings.displaySettings.addPreviewSavedDisplay()
        seedItems(appState)
        let page = page(FollowsSimpleMode(general: settings.general, page: sample.page(appState)), appState: appState)
        let full = await page.texts(once: sample.extra)
        #expect(full.contains { $0.contains(sample.extra) }, "Full shows it")
        if let reworded = sample.reworded {
            #expect(full.contains { $0.contains(reworded.full) })
        }

        settings.general.simpleMode = true
        await page.settle { !page.texts().contains { $0.contains(sample.extra) } }
        let texts = page.texts()
        #expect(!texts.contains { $0.contains(sample.extra) })
        #expect(texts.contains { $0.contains(sample.kept) })
        if let reworded = sample.reworded {
            #expect(!texts.contains { $0.contains(reworded.full) })
            #expect(texts.contains { $0.contains(reworded.simple) })
        }
    }

    @Test("Simple Mode's words leave out what it hides, and Full's still point there", arguments: SimpleModeWording.allCases)
    func simpleModeWording(_ wording: SimpleModeWording) {
        #expect(wording.text(simpleMode: false).contains(wording.pointer))
        let simple = wording.text(simpleMode: true)
        #expect(!simple.contains(wording.pointer))
        #expect(simple.contains(wording.kept))
    }

    @Test("Simple Mode shows a short page's tabs as one page, and Full keeps the tabs", arguments: MergedTabsPage.allCases)
    func simpleModeMergedTabs(_ merged: MergedTabsPage) async throws {
        let appState = AppState()
        let settings = appState.settings
        settings.general.simpleMode = false
        settings.displaySettings.addPreviewSavedDisplay()
        let page = page(FollowsSimpleMode(general: settings.general, page: merged.sample.page(appState)), appState: appState)
        let full = await page.texts(once: merged.rows[0])
        #expect(!page.elements(role: .radioButton, label: merged.tab).isEmpty, "Full keeps the tabs")
        for row in merged.rows.dropFirst() {
            #expect(!full.contains { $0.contains(row) }, "Full shows the open tab only")
        }

        settings.general.simpleMode = true
        await page.settle { page.elements(role: .radioButton, label: merged.tab).isEmpty }
        let texts = page.texts()
        #expect(page.elements(role: .radioButton, label: merged.tab).isEmpty)
        for row in merged.rows {
            #expect(texts.contains { $0.contains(row) }, "\(row) shows")
        }

        // The page at the window's usual size, for a reviewer to look at.
        appState.navigationState.settingsNavigationIdentifier = merged.pane
        let size = SettingsWindowMetrics.fullDefault
        let window = OffscreenRender(
            SettingsView(appState: appState, navigationState: appState.navigationState, generalSettings: settings.general)
                .environment(appState)
                .frame(width: size.width, height: size.height),
            size: size
        )
        _ = await window.texts(once: merged.rows[0])
        Attachment.record(try window.png(), named: "simple-\(merged).png")
    }

    /// The settings window at its usual size, with Simple Mode folding pages as the app does.
    private func settingsWindow(_ appState: AppState) -> OffscreenRender<some View> {
        appState.settings.general.performSetup(with: appState)
        let size = SettingsWindowMetrics.fullDefault
        return OffscreenRender(
            SettingsView(appState: appState, navigationState: appState.navigationState, generalSettings: appState.settings.general)
                .environment(appState)
                .frame(width: size.width, height: size.height),
            size: size
        )
    }

    /// The form's scroll view, the widest in the window.
    private func form(in window: OffscreenRender<some View>) throws -> NSScrollView {
        try #require(window.views(NSScrollView.self).max { $0.frame.width < $1.frame.width })
    }

    @Test("Simple Mode shows the pages a page takes under their headings, and Full keeps them apart", arguments: MergedPage.allCases)
    func simpleModeMergedPage(_ merged: MergedPage) async throws {
        let appState = AppState()
        appState.settings.displaySettings.addPreviewSavedDisplay()
        appState.navigationState.settingsNavigationIdentifier = merged.page
        let window = settingsWindow(appState)
        let full = await window.texts(once: merged.first)
        for row in merged.rows {
            #expect(!full.contains { $0.contains(row) }, "Full keeps \(row) on its own page")
        }

        appState.settings.general.simpleMode = true
        await window.settle { window.texts().contains { $0.contains(merged.rows[0]) } }
        let texts = window.texts()
        for heading in merged.headings {
            #expect(texts.contains(heading), "\(heading) heads its rows")
        }
        for row in [merged.first] + merged.rows {
            #expect(texts.contains { $0.contains(row) }, "\(row) shows")
        }
        #expect(appState.navigationState.settingsNavigationIdentifier == merged.page)

        // The page at its top and scrolled to its end, in a light window opened on it so no page
        // change is still fading in, for a reviewer to look at.
        let shown = settingsWindow(appState)
        appState.settings.general.settingsAppearance = .light
        _ = await shown.texts(once: merged.first)
        await settled(shown)
        Attachment.record(try shown.png(), named: "\(merged.shot).png")
        let form = try form(in: shown)
        let height = try #require(form.documentView).frame.height
        form.contentView.scroll(to: NSPoint(x: 0, y: height - form.contentView.bounds.height))
        form.reflectScrolledClipView(form.contentView)
        await settled(shown)
        Attachment.record(try shown.png(), named: "\(merged.endShot).png")
    }

    /// Waits until two draws in a row match.
    private func settled(_ window: OffscreenRender<some View>) async {
        var last = Data()
        _ = await window.pixels { drawn in
            defer { last = drawn }
            return drawn == last
        }
    }

    @Test("In Simple Mode a search result on a folded page opens the page that shows it and scrolls to its row", arguments: MergedPage.allCases)
    func simpleModeSearchFindsFoldedRow(_ merged: MergedPage) async throws {
        let appState = AppState()
        Defaults.set(true, forKey: .simpleMode)
        let navigation = appState.navigationState
        navigation.settingsNavigationIdentifier = merged.page
        let window = settingsWindow(appState)
        _ = await window.texts(once: merged.first)
        let form = try form(in: window)
        let top = form.contentView.bounds.minY

        var query = ""
        let result = try #require(SearchIndex.entry(withID: merged.result))
        SettingsSearchNavigation.selectSearchResult(result, navigationState: navigation, query: &query)
        await window.settle { form.contentView.bounds.minY > top }
        #expect(form.contentView.bounds.minY > top, "the row sits below the window")
        #expect(navigation.settingsNavigationIdentifier == merged.page)
        #expect(navigation.requestedSettingsRow == nil)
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
        if ScreenCapture.hasCachedScreenRecordingPermission {
            #expect(texts.contains { $0.contains("band at the top of the display") })
        } else {
            #expect(texts.contains { $0.contains("is capturing nothing") })
        }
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

    @Test("The folded bar names each section with its count, with a sort menu, and marks the one a drag hovers")
    func foldedMenuBar() async throws {
        let appState = AppState()
        seedItems(appState)
        let page = page(FoldedMenuBar(itemManager: appState.itemManager), appState: appState)
        // The seeded items' apps aren't running, so the bars list none of them.
        let heading = { (name: String) in page.texts().contains { $0.hasPrefix(name) && $0.contains("0 items") } }
        await page.settle { heading("Hidden") }
        #expect(heading("Visible") && heading("Hidden"))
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
}

/// A page Simple Mode keeps, with words from a row it leaves out and from a row that stays.
enum SimpleModeSample: CaseIterable {
    case general, layout, visibility, appearance, thawBar, displays, shortcuts, privacy, troubleshooting

    var extra: String {
        switch self {
        case .general: "Show Dock icon while Settings is open"
        case .layout: "fit into Hidden"
        case .visibility: "Remember last search"
        case .appearance: "Round screen corners"
        case .thawBar: "Always show hidden items"
        case .displays: "When spacing changes"
        case .shortcuts: "Reveal the menu bar"
        case .privacy: "Apps that change settings"
        case .troubleshooting: "Maximum file size"
        }
    }

    var kept: String {
        switch self {
        case .general: "Launch at Login"
        case .layout: "Hide the System & App Protection Override indicator"
        case .visibility: "Hide items again"
        case .appearance: "Separate looks for Light and Dark Mode"
        case .thawBar: "\(Constants.displayName) Bar"
        case .displays: "Menu bar item spacing"
        case .shortcuts: "Hide or show app menus"
        case .privacy: "Permissions"
        case .troubleshooting: "Detailed logging"
        }
    }

    /// Words a kept row has only in Full, pointing at something Simple Mode leaves out, and words only Simple Mode's version has.
    var reworded: (full: String, simple: String)? {
        switch self {
        case .privacy: ("turn Widgets off in Modules", "send network details.")
        case .troubleshooting: ("lists recent item moves below", "troubleshooting. Turn it off")
        default: nil
        }
    }

    @MainActor
    func page(_ appState: AppState) -> AnyView {
        let settings = appState.settings
        return switch self {
        case .general: AnyView(GeneralSettingsPane(settings: settings.general))
        case .layout: AnyView(MenuBarLayoutSettingsPane(itemManager: appState.itemManager))
        case .visibility: AnyView(MenuBarAccessPane(settings: settings.visibility))
        case .appearance: AnyView(MenuBarAppearanceSettingsPane(appearanceManager: appState.appearanceManager))
        case .thawBar: AnyView(ThawBarSettingsPane(displaySettings: settings.displaySettings))
        case .displays: AnyView(DisplaySettingsPane(displaySettings: settings.displaySettings))
        case .shortcuts: AnyView(HotkeysSettingsPane(settings: settings.hotkeys))
        case .privacy: AnyView(PrivacySettingsPane(updatesManager: appState.updatesManager, privacySettings: settings.privacy))
        case .troubleshooting: AnyView(ToolsSettingsPane(settings: settings.tools))
        }
    }
}

/// Words Simple Mode changes that a page doesn't show at first: in a popover, another tab, a dialog or an
/// empty list. Full's text points at something Simple Mode leaves out; Simple Mode's keeps the rest.
enum SimpleModeWording: CaseIterable {
    case appMenus, rebuildDetail, rebuildConfirmation, noDisplays

    @MainActor
    func text(simpleMode: Bool) -> String {
        let resource = switch self {
        case .appMenus: AppMenuHidingRow.more(simpleMode: simpleMode)
        case .rebuildDetail: ToolsSettingsPane.rebuildDetail(simpleMode: simpleMode)
        case .rebuildConfirmation: MaintenanceToolAction.resetMenuBarLayoutPositions.confirmationMessage(simpleMode: simpleMode)
        case .noDisplays: ThawBarSettingsPane.noDisplaysNote(simpleMode: simpleMode)
        }
        return String(localized: resource)
    }

    var pointer: String {
        switch self {
        case .appMenus: "On the desktop"
        case .rebuildDetail: "Layout backups below"
        case .rebuildConfirmation: "Layout backups on this page"
        case .noDisplays: "under Template"
        }
    }

    var kept: String {
        switch self {
        case .appMenus: "show itself in the Dock"
        case .rebuildDetail, .rebuildConfirmation: "restore it from Layout backups in All Settings"
        case .noDisplays: "No displays are known yet."
        }
    }
}

/// A page Simple Mode shows without its tabs: a row from each tab, in order, and a later tab's title.
enum MergedTabsPage: CaseIterable {
    case shortcuts, thawBar, troubleshooting

    var sample: SimpleModeSample {
        switch self {
        case .shortcuts: .shortcuts
        case .thawBar: .thawBar
        case .troubleshooting: .troubleshooting
        }
    }

    var pane: SettingsNavigationIdentifier {
        switch self {
        case .shortcuts: .hotkeys
        case .thawBar: .thawBar
        case .troubleshooting: .tools
        }
    }

    var tab: String {
        switch self {
        case .shortcuts: "Menu Bar Items"
        case .thawBar: "All Displays"
        case .troubleshooting: "Repair"
        }
    }

    var rows: [String] {
        switch self {
        case .shortcuts: ["Show or hide hidden items", "Search menu bar items", "Bar on or off"]
        case .thawBar: ["Applies to", "Own look", "Bar position"]
        case .troubleshooting: ["Detailed logging", "Restart Menu Bar", "All settings"]
        }
    }
}

/// A Simple Mode page that shows other pages: a row from its top, the headings and a row from
/// each page it takes, and a search result far down it.
enum MergedPage: CaseIterable {
    case general, advanced

    var page: SettingsNavigationIdentifier {
        switch self {
        case .general: .general
        case .advanced: .privacy
        }
    }

    var first: String {
        switch self {
        case .general: "Launch at Login"
        case .advanced: "No analytics or tracking"
        }
    }

    var headings: [String] {
        switch self {
        case .general: ["Visibility", "Displays"]
        case .advanced: ["Troubleshooting"]
        }
    }

    var rows: [String] {
        switch self {
        case .general: ["Hide items again", "Menu bar item spacing"]
        case .advanced: ["Detailed logging", "Restart Menu Bar"]
        }
    }

    var result: String {
        switch self {
        case .general: "displays.itemSpacing"
        case .advanced: "tools.resetAllSettings"
        }
    }

    var shot: String {
        switch self {
        case .general: "simple-sidebar-general"
        case .advanced: "simple-advanced"
        }
    }

    var endShot: String {
        "simple-\(self)-end"
    }
}

/// A page that follows Simple Mode as the settings window does.
private struct FollowsSimpleMode: View {
    let general: GeneralSettings
    let page: AnyView

    var body: some View {
        page.environment(\.settingsSimpleMode, general.simpleMode)
    }
}
