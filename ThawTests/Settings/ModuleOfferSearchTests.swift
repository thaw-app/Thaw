//
//  ModuleOfferSearchTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw
import ThawModuleKit

/// Searching for what a module that is off does finds one result that turns the module on.
@MainActor
@Suite("Search offers a module that is off", .serialized, .scratchDefaults)
struct ModuleOfferSearchTests {
    private func search(_ query: String, off: Set<SettingsNavigationIdentifier>, offered: Set<SettingsNavigationIdentifier>) -> [SearchGroup] {
        let searchModel = SearchModel()
        searchModel.turnedOffPanes = off
        searchModel.offeredPanes = offered
        searchModel.searchText = query
        return searchModel.displayedGroups
    }

    private func entries(on pane: SettingsNavigationIdentifier, in groups: [SearchGroup]) -> [String] {
        groups.first { $0.pane == pane }?.entries.map(\.id) ?? []
    }

    @Test("A match on an off module's page becomes the one offer to turn it on, and its own rows stay out")
    func offerReplacesRows() throws {
        let groups = search("icon changes", off: [.triggers], offered: [.triggers])
        #expect(entries(on: .triggers, in: groups) == ["offer.triggers"])
        let offer = try #require(groups.first { $0.pane == .triggers }?.entries.first)
        #expect(offer.localizedTitle(in: Locale(identifier: "en")) == "Turn On Triggers")
        #expect(offer.descriptionText?.contains("Shows chosen menu bar items") == true)
        #expect(ModuleOffer.pane(of: offer) == .triggers)
        #expect(entries(on: .modules, in: groups).contains("modules.triggers"), "the Modules page's switch still shows")

        let profiles = search("profile", off: [.profiles], offered: [.profiles])
        #expect(entries(on: .profiles, in: profiles) == ["offer.profiles"])
    }

    @Test("No offer for a page the query doesn't reach, one that can't be turned on, or one that is on")
    func noOffer() {
        #expect(entries(on: .triggers, in: search("hover delay", off: [.triggers], offered: [.triggers])).isEmpty)
        #expect(entries(on: .triggers, in: search("icon changes", off: [.triggers], offered: [])).isEmpty)
        #expect(entries(on: .triggers, in: search("icon changes", off: [], offered: [.triggers])).contains("automation.menuBarItemAlertReveals"))
        #expect(!entries(on: .triggers, in: search("icon changes", off: [], offered: [.triggers])).contains("offer.triggers"))
    }

    @Test("Simple Mode offers nothing, as it leaves the modules out")
    func simpleMode() {
        let searchModel = SearchModel()
        searchModel.isSimpleMode = true
        searchModel.turnedOffPanes = [.profiles, .triggers]
        searchModel.offeredPanes = [.profiles, .triggers]
        searchModel.searchText = "profile"
        #expect(!searchModel.displayedGroups.flatMap(\.entries).contains { ModuleOffer.pane(of: $0) != nil })
    }

    @Test("Profiles can always be offered, a module only when it is installed and allowed to run")
    func offered() {
        let system = ModuleHostTests.FakeSystem()
        system.savedEnabled = []
        _ = system.addModule("triggers")
        _ = system.addModule("widgets", team: "OTHER")
        let host = ModuleHost(environment: system.environment())
        host.refresh()
        let off: Set<SettingsNavigationIdentifier> = [.profiles, .triggers, .widgets, .scripts]
        #expect(ModuleOffer.offered(turnedOff: off, moduleHost: host) == [.profiles, .triggers])
    }

    @Test("Choosing an offer turns the module on with its usual switch")
    func turningOn() async {
        let profiles = ProfilesFeature()
        profiles.isOn = false
        let system = ModuleHostTests.FakeSystem()
        system.savedEnabled = []
        let triggers = system.addModule("triggers")
        let host = ModuleHost(environment: system.environment())
        host.refresh()

        ModuleOffer.turnOn(.profiles, moduleHost: host, profiles: profiles)
        #expect(profiles.isOn)
        ModuleOffer.turnOn(.triggers, moduleHost: host, profiles: profiles)
        #expect(host.isEnabled(.triggers), "on before the page opens")
        #expect(system.savedEnabled == ["triggers"])
        for _ in 0 ..< 100 where system.launched.isEmpty {
            await Task.yield()
        }
        #expect(system.launched == [triggers])
    }
}
