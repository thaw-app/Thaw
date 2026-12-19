//
//  PunktoHiddenAppBadgesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
@testable import PunktoEngine
import Testing

@MainActor
struct PunktoHiddenAppBadgesTests {
    @Test("Only the hidden apps' Dock badges show")
    func hiddenAppsOnly() async {
        // Asleep, the badges read the Dock only when the test asks.
        let gate = IdleGate(center: NotificationCenter())
        gate.note(.displaysSlept)
        let core = HiddenAppBadges(
            readTiles: { [DockAppTile(bundlePath: "/Applications/Mail.app", badge: "2"), DockAppTile(bundlePath: "/Applications/Notes.app", badge: "1")] },
            runningBundleIDsByPath: { ["/Applications/Mail.app": "com.example.Mail", "/Applications/Notes.app": "com.example.Notes"] },
            idleGate: gate
        )
        let badges = PunktoHiddenAppBadges(badges: core, hiddenBundleIDs: { ["com.example.Mail"] })
        #expect(badges.isEmpty)

        await core.refresh()
        #expect(!badges.isEmpty)
        #expect(badges.label(forBundleID: "com.example.Mail") == "2")
        #expect(badges.label(forBundleID: "com.example.Notes") == nil)
    }
}
