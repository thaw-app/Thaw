//
//  AppLaunchRescanTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Rescans after app launches", .serialized, .scratchDefaults)
struct AppLaunchRescanTests {
    @Test("Launches that arrive while the rescan waits are handed over once, in order")
    func launchesAreTakenOnce() {
        let arrivals = LaunchedApps()
        arrivals.add([.current])
        arrivals.add([.current])
        #expect(arrivals.take().count == 2)
        #expect(arrivals.take().isEmpty)
    }

    @Test("An app counts as having items when Thaw lists one of its process")
    func ownsItems() {
        let manager = AppState().itemManager
        manager.itemCache = MenuBarItemCache(displayID: nil)
        manager.knownItemIdentifiers = []
        #expect(!manager.ownsMenuBarItems(.current))
        manager.itemCache[.visible] = [LayoutEditorWorld.item("Own")]
        #expect(manager.ownsMenuBarItems(.current))
    }

    @Test("Only the relaunch of an app with a known item holds the bar")
    func relaunchSettles() {
        let manager = AppState().itemManager
        manager.knownItemIdentifiers = ["com.example.tracked:Item-0"]
        let before = manager.barSettling.isSettling
        manager.noteAppLaunched(bundleID: "com.example.unrelated", processIdentifier: nil)
        #expect(manager.barSettling.isSettling == before)
        manager.noteAppLaunched(bundleID: "com.example.tracked", processIdentifier: nil)
        #expect(manager.barSettling.isSettling)
    }

    @Test("With every launched app gone, no rescan reads the bar")
    func nothingToRescan() async {
        let manager = AppState().itemManager
        manager.periodicWindowListSignature = [7]
        await manager.refreshForLaunchedApps([], pause: .zero)
        #expect(manager.periodicWindowListSignature == [7])
    }

    @Test("Pictures are not taken again without Native hiding")
    func renewalNeedsNativeHiding() {
        let appState = AppState()
        let covered = CoveredBar(appState: appState)
        #expect(covered.renewal() == nil)
    }
}
