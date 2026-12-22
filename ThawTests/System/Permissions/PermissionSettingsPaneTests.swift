//
//  PermissionSettingsPaneTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

/// How a permission with a settings pane sends the user there and hears the grant on return.
/// The pane is recorded, not opened, and activation is posted to a private center.
@MainActor
@Suite("Permission settings pane")
struct PermissionSettingsPaneTests {
    private let pane = URL(fileURLWithPath: "/nonexistent/thaw-test-pane")

    @Test("A request that showed no prompt opens the settings pane")
    func unpromptedRequestOpensThePane() {
        let probe = PermissionProbe()
        let permission = makePermission(probe: probe, settingsURL: pane, reply: (false, false))
        defer { permission.stopCheck() }

        permission.performRequest()

        #expect(probe.opened == [pane])
    }

    @Test("A request that showed a prompt leaves the settings pane closed")
    func promptedRequestLeavesThePaneClosed() {
        let probe = PermissionProbe()
        let permission = makePermission(probe: probe, settingsURL: pane, reply: (false, true))
        defer { permission.stopCheck() }

        permission.performRequest()

        #expect(probe.opened.isEmpty)
    }

    @Test("A grant made in System Settings is recognized when the app becomes active again")
    func returnFromSettingsRefreshes() async {
        let probe = PermissionProbe()
        let center = NotificationCenter()
        let permission = makePermission(probe: probe, settingsURL: pane, reply: (false, false), center: center)
        defer { permission.stopCheck() }
        permission.performRequest()

        probe.granted = true
        center.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        // Activation is delivered on the main run loop, so the grant can't be read at once.
        await waitUntil { permission.hasPermission }

        #expect(permission.hasPermission)
    }

    @Test("Once checking stops, a return to the app no longer re-checks")
    func stoppedCheckIgnoresActivation() async throws {
        let probe = PermissionProbe()
        let center = NotificationCenter()
        let permission = makePermission(probe: probe, settingsURL: pane, reply: (false, false), center: center)
        permission.performRequest()
        permission.stopCheck()

        probe.granted = true
        center.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        try await Task.sleep(for: .milliseconds(200))

        #expect(!permission.hasPermission)
    }
}
