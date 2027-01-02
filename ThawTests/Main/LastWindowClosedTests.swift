//
//  LastWindowClosedTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

/// Covers when Thaw leaves the front after its last window closed.
@Suite("Last window closed")
struct LastWindowClosedTests {
    private func shouldDeactivate(
        isActive: Bool = true,
        activationPolicy: NSApplication.ActivationPolicy = .regular,
        isHidingApplicationMenus: Bool = false
    ) -> Bool {
        AppDelegate.shouldDeactivateAfterLastWindowClosed(
            isActive: isActive,
            activationPolicy: activationPolicy,
            isHidingApplicationMenus: isHidingApplicationMenus
        )
    }

    @Test("Closing Settings lets the previous app back in front")
    func closingSettingsDeactivates() {
        #expect(shouldDeactivate())
    }

    /// Otherwise an app's long menus return while always-hidden items are
    /// shown, and macOS drops the items that no longer fit.
    @Test("Thaw stays in front while it hides the application menus")
    func hidingApplicationMenusKeepsThawInFront() {
        #expect(!shouldDeactivate(isHidingApplicationMenus: true))
    }

    @Test("Nothing happens when Thaw isn't in front as a regular app")
    func backgroundAppIsLeftAlone() {
        #expect(!shouldDeactivate(isActive: false))
        #expect(!shouldDeactivate(activationPolicy: .accessory))
    }
}
