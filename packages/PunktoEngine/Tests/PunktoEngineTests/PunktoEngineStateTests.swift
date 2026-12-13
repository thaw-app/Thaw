//
//  PunktoEngineStateTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
@testable import PunktoEngine
import Testing

extension PunktoEngineTests {
    @Suite("Where the engine keeps its saved state")
    @MainActor
    struct DefaultsSuiteNameTests {
        @Test("The suite is named after the own bundle ID", arguments: [
            ("com.example.punkto", "com.example.punkto.engine"),
            ("org.thaw.punkto", "org.thaw.punkto.engine"),
        ])
        func namedAfterBundleID(own: String, expected: String) {
            #expect(PunktoEngineState.defaultsSuiteName(forOwnBundleID: own) == expected)
        }

        @Test("A missing or empty bundle ID uses the fallback suite", arguments: [nil, ""] as [String?])
        func fallbackForMissingBundleID(own: String?) {
            #expect(PunktoEngineState.defaultsSuiteName(forOwnBundleID: own) == PunktoEngineState.fallbackSuiteName)
        }

        @Test("The suite name never equals the bundle ID, so it can't open the app's own domain")
        func neverTheAppsOwnDomain() {
            let own = "com.example.punkto"
            #expect(PunktoEngineState.defaultsSuiteName(forOwnBundleID: own) != own)
        }

        @Test("makeDefaults opens the named suite, and the public facade opens the same one")
        func makeDefaultsOpensTheNamedSuite() throws {
            let own = "org.thaw.punkto.engine.tests.\(UUID().uuidString)"
            let suite = PunktoEngineState.defaultsSuiteName(forOwnBundleID: own)
            defer { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }

            let key = "PunktoEngineTests.marker"
            PunktoEngineState.makeDefaults(forOwnBundleID: own).set("written", forKey: key)

            #expect(UserDefaults(suiteName: suite)?.string(forKey: key) == "written")
            #expect(PunktoOrderEngine.defaults(forOwnBundleID: own).string(forKey: key) == "written")
        }
    }

    @Suite("The control items the engine reads from Punkto")
    @MainActor
    struct ControlItemMappingTests {
        @Test("Visible and Hidden map to their own windows")
        func mapsEachSectionToItsWindow() throws {
            let scratch = try ScratchStore(install: false)
            let visible = NSWindow()
            let hidden = NSWindow()
            let state = PunktoEngineState(
                defaults: scratch.defaults,
                ownBundleID: "org.thaw.punkto.tests",
                controlWindows: { .init(visible: visible, hidden: hidden) }
            )
            #expect(state.menuBarManager.controlItem(withName: .visible)?.window === visible)
            #expect(state.menuBarManager.controlItem(withName: .hidden)?.window === hidden)
        }

        @Test("Always Hidden has no control item in Punkto")
        func alwaysHiddenHasNone() throws {
            let scratch = try ScratchStore(install: false)
            let state = PunktoEngineState(
                defaults: scratch.defaults,
                ownBundleID: "org.thaw.punkto.tests",
                controlWindows: { .init(visible: NSWindow(), hidden: NSWindow()) }
            )
            #expect(state.menuBarManager.controlItem(withName: .alwaysHidden) == nil)
        }

        @Test("A section whose window Punkto hasn't supplied yet has no control item")
        func missingWindowHasNone() throws {
            let scratch = try ScratchStore(install: false)
            let state = PunktoEngineState(defaults: scratch.defaults, ownBundleID: "org.thaw.punkto.tests")
            #expect(state.menuBarManager.controlItem(withName: .visible) == nil)
            #expect(state.menuBarManager.controlItem(withName: .hidden) == nil)
        }

        @Test("Native hiding hands the engine the hidden apps; otherwise it gets none")
        func nativeHiddenBundleIDsFollowTheHidingMethod() throws {
            let scratch = try ScratchStore(install: false)
            var native = false
            let state = PunktoEngineState(
                defaults: scratch.defaults,
                ownBundleID: "org.thaw.punkto.tests",
                hiddenBundleIDs: { ["com.example.a"] },
                usesNativeHiding: { native }
            )
            #expect(state.menuBarManager.nativeHiddenBundleIDs.isEmpty)
            native = true
            #expect(state.menuBarManager.nativeHiddenBundleIDs == ["com.example.a"])
        }
    }
}
