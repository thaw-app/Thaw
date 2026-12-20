//
//  AutomationOverviewRenderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Testing
@testable import Thaw
import ThawModuleKit
import ThawUI

/// The Modules page's overview and the lines that offer a module where its feature is missed,
/// drawn off screen against an AppState that is never started. Modules come from a fake system,
/// and the module rules from the test, never from the module apps' own settings.
@MainActor
@Suite("What runs on its own, and module offers, rendering", .serialized, .scratchDefaults)
struct AutomationOverviewRenderTests {
    private static let size = CGSize(width: 760, height: 1200)

    private func moduleHost(_ system: ModuleHostTests.FakeSystem) -> ModuleHost {
        let host = ModuleHost(environment: system.environment())
        host.refresh()
        return host
    }

    /// An app state with no automatic Zen Mode, so only what a test switches on shows.
    private func quietAppState() -> AppState {
        let appState = AppState()
        appState.settings.visibility.autoZenWhileSharingScreen = false
        appState.settings.visibility.zenModeWhileRecording = false
        return appState
    }

    private func overview(
        _ appState: AppState,
        host: ModuleHost,
        log: AutomationLog = AutomationLog(),
        rules: AutomationModuleRules = AutomationModuleRules(),
        textSize: ThawTextSize = .default
    ) -> OffscreenRender<AnyView> {
        OffscreenRender(
            settingsPage: ThawForm {
                AutomationOverviewSections(moduleHost: host, profiles: appState.profilesFeature, log: log, readModuleRules: { rules })
            }
            .thawTextSize(textSize),
            appState: appState,
            size: Self.size
        )
    }

    private func button(in page: OffscreenRender<AnyView>, containing text: String) throws -> NSObject {
        try #require(page.elements().first {
            OffscreenAccessibility.role(of: $0) == .button && OffscreenAccessibility.label(of: $0)?.contains(text) == true
        }, "no button with \(text)")
    }

    @Test("With nothing switched on, the overview says so in one line and leaves out Recently")
    func empty() async {
        let appState = quietAppState()
        appState.profilesFeature.isOn = false
        let system = ModuleHostTests.FakeSystem()
        system.savedEnabled = []
        let page = overview(appState, host: moduleHost(system))
        let texts = await page.texts(once: "Nothing runs on its own yet.")
        #expect(texts.contains { $0.contains("Nothing runs on its own yet.") })
        #expect(!texts.contains("Recently"))
        #expect(!texts.contains("When"), "no columns without rows")
    }

    @Test(
        "A profile's rule opens Profiles with that profile picked, and a trigger's opens its module",
        arguments: [ThawTextSize.default, .extraLarge]
    )
    func rowsOpenTheirEditors(textSize: ThawTextSize) async throws {
        let appState = quietAppState()
        appState.profilesFeature.isOn = true
        let office = UUID()
        var profile = ProfileMetadata(id: office, name: "Office", createdAt: .now, modifiedAt: .now)
        profile.associatedDisplayUUID = "STUDIO"
        profile.associatedDisplayName = "Studio Display"
        appState.profileManager.profiles = [profile]
        let system = ModuleHostTests.FakeSystem()
        system.savedEnabled = ["triggers"]
        let triggers = system.addModule("triggers")
        let chat = SavedTriggers.Rule(appName: "Chat", targets: [.init(id: "test.chat:Item", name: "Calls")], isEnabled: true)
        let page = overview(appState, host: moduleHost(system), rules: AutomationModuleRules(triggers: .rules([chat])), textSize: textSize)

        let texts = await page.texts(once: "Studio Display is the active display")
        for shown in ["Studio Display is the active display", "Apply Office", "Chat runs", "Show Calls"] {
            #expect(texts.contains { $0.contains(shown) }, "\(shown) shows at \(textSize)")
        }

        OffscreenAccessibility.press(try button(in: page, containing: "Apply Office"))
        let navigation = appState.navigationState
        await page.settle { navigation.settingsNavigationIdentifier == .profiles }
        #expect(navigation.settingsNavigationIdentifier == .profiles)
        #expect(navigation.requestedProfileID == office)

        OffscreenAccessibility.press(try button(in: page, containing: "Chat runs"))
        await page.settle { system.windowsShown == [triggers] }
        #expect(system.windowsShown == [triggers], "a trigger is edited in the Triggers window")
    }

    @Test("Recently lists what Thaw did on its own, newest first, with why")
    func recently() async {
        let appState = quietAppState()
        appState.profilesFeature.isOn = false
        let system = ModuleHostTests.FakeSystem()
        system.savedEnabled = []
        let log = AutomationLog()
        log.record(.zenModeOn(.camera))
        log.record(.appliedProfile(name: "Office", cause: .display(name: "Studio Display")))
        let page = overview(appState, host: moduleHost(system), log: log)

        let texts = await page.texts(once: "Recently")
        let applied = texts.firstIndex { $0.contains("Applied Office") }
        let zen = texts.firstIndex { $0.contains("Turned on Zen Mode") }
        #expect(applied != nil && zen != nil)
        #expect(applied ?? 0 < zen ?? 0, "newest first")
        #expect(texts.contains { $0.contains("Studio Display became the active display") })
        #expect(texts.contains { $0.contains("The camera turned on") })
    }

    // MARK: Module offers

    private func offerLine(_ host: ModuleHost, appState: AppState, simpleMode: Bool = false) -> OffscreenRender<AnyView> {
        OffscreenRender(
            settingsPage: ThawForm {
                ThawSection {
                    ModuleOfferRow.showWhileAppRuns(moduleHost: host, navigationState: appState.navigationState)
                }
            }
            .environment(\.settingsSimpleMode, simpleMode),
            appState: appState,
            size: CGSize(width: 760, height: 300)
        )
    }

    @Test("Visibility offers Triggers while it is off, and its button turns it on and opens Triggers")
    func triggersOffer() async throws {
        let appState = AppState()
        let system = ModuleHostTests.FakeSystem()
        system.savedEnabled = []
        _ = system.addModule("triggers")
        let host = moduleHost(system)
        let page = offerLine(host, appState: appState)

        let line = "To show items while an app runs, turn on Triggers."
        #expect(await page.texts(once: line).contains(line))
        try page.press("Turn On Triggers")
        await page.settle { host.isEnabled(.triggers) }
        #expect(system.savedEnabled == ["triggers"])
        #expect(appState.navigationState.settingsNavigationIdentifier == .triggers)
        await page.settle { !page.texts().contains(line) }
        #expect(!page.texts().contains(line), "the line goes once Triggers is on")
    }

    @Test("No offer without the module, or in Simple Mode")
    func noOffer() async {
        let appState = AppState()
        let missing = ModuleHostTests.FakeSystem()
        missing.savedEnabled = []
        let notInstalled = offerLine(moduleHost(missing), appState: appState)
        await notInstalled.settle(within: .seconds(2)) { false }
        #expect(notInstalled.elements(role: .button, label: "Turn On Triggers").isEmpty)

        let installed = ModuleHostTests.FakeSystem()
        installed.savedEnabled = []
        _ = installed.addModule("triggers")
        let simple = offerLine(moduleHost(installed), appState: appState, simpleMode: true)
        await simple.settle(within: .seconds(2)) { false }
        #expect(simple.elements(role: .button, label: "Turn On Triggers").isEmpty)
    }
}
