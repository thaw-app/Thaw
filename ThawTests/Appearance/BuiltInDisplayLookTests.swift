//
//  BuiltInDisplayLookTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import Testing
@testable import Thaw

@MainActor
@Suite("The look on the built-in display only", .serialized, .scratchDefaults)
struct BuiltInDisplayLookTests {
    @Test("Built-in only keeps just the built-in displays, which can be none")
    func displayRule() {
        let displays = [(id: 1, builtIn: false), (id: 2, builtIn: true), (id: 3, builtIn: false)]
        func shown(builtInOnly: Bool, from displays: [(id: Int, builtIn: Bool)]) -> [Int] {
            NSScreen.displaysShowingLook(displays, builtInOnly: builtInOnly, isBuiltIn: \.builtIn).map(\.id)
        }
        #expect(shown(builtInOnly: false, from: displays) == [1, 2, 3])
        #expect(shown(builtInOnly: true, from: displays) == [2])
        #expect(shown(builtInOnly: true, from: displays.filter { !$0.builtIn }).isEmpty)
    }

    @Test("The screens that show the look are this Mac's own, all of them unless built-in only")
    func liveScreens() {
        #expect(NSScreen.screensShowingLook(builtInOnly: false) == NSScreen.managedScreens)
        let builtIn = NSScreen.screensShowingLook(builtInOnly: true)
        #expect(builtIn.allSatisfy { CGDisplayIsBuiltin($0.displayID) != 0 })
    }

    @Test("Settings and its search offer the option where there is a built-in display, and always while it is on")
    func offeredWhereUseful() {
        let hasBuiltIn = !NSScreen.screensShowingLook(builtInOnly: true).isEmpty
        #expect(NSScreen.offersBuiltInDisplayOnly(isOn: true))
        #expect(NSScreen.offersBuiltInDisplayOnly(isOn: false) == hasBuiltIn)

        func searchFindsIt() -> Bool {
            let search = SearchModel()
            search.searchText = "Built-in display only"
            return search.displayedGroups.flatMap(\.entries).contains { $0.id == "appearance.showLookOnBuiltInDisplayOnly" }
        }
        #expect(searchFindsIt() == hasBuiltIn)
        Defaults.set(true, forKey: .showLookOnBuiltInDisplayOnly)
        #expect(searchFindsIt())
    }

    @Test("The setting persists, and each change tells the overlays to recount their displays")
    func settingPersistsAndAnnounces() {
        let settings = AppearanceSettings()
        var changes = 0
        let watch = settings.lookDisplaysChanged.sink { changes += 1 }
        defer { watch.cancel() }
        settings.showLookOnBuiltInDisplayOnly = true
        settings.showLookOnBuiltInDisplayOnly = true
        #expect(changes == 1)

        let reloaded = AppearanceSettings()
        reloaded.loadInitialState()
        #expect(reloaded.showLookOnBuiltInDisplayOnly)

        settings.showLookOnBuiltInDisplayOnly = false
        #expect(changes == 2)
        #expect(!Defaults.bool(forKey: .showLookOnBuiltInDisplayOnly))
    }

    @Test("Resetting the appearance shows the look on every display again")
    func resetShowsEverywhere() {
        let settings = AppSettings()
        settings.appearance.showLookOnBuiltInDisplayOnly = true
        settings.resetAppearance()
        #expect(!settings.appearance.showLookOnBuiltInDisplayOnly)
    }
}
