//
//  SettingsLinkVisibilityTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// The Visibility page in the settings process and Zen Mode in the app. Each end has its own AppState, never started.
@MainActor
@Suite("Settings process link, Visibility page", .serialized, .scratchDefaults)
struct SettingsLinkVisibilityTests {
    private typealias Link = VisibilitySettingsLink

    @Test("The page says why the app's Zen Mode is on, and its button turns it off without turning it back on")
    func zenModeAcrossTheLink() throws {
        let appState = AppState()
        let manager = appState.menuBarManager
        let childState = AppState()
        let page = childState.menuBarManager.automaticZenRequests
        let appSide = Link.app(manager)
        let childSide = Link.child(childState.menuBarManager)
        func send() throws {
            let payload = try #require(appSide.statuses[Link.zenMode]?())
            childSide.statuses[Link.zenMode]?(payload)
        }
        let remote = SettingsRemote { message in
            guard case let .command(name, payload) = message else { return }
            appSide.commands[name]?(payload)
        }

        manager.setAutomaticZenMode(.screenMirrored, reason: .screenSharing)
        try send()
        #expect(page.cause == .screenMirrored)

        Link.turnOffZenMode(childState.menuBarManager, remote: remote)
        #expect(!manager.isZenModeActive)
        try send()
        #expect(page.cause == nil)

        // A page that read Zen Mode as on before it went off must not turn it on again.
        Link.turnOffZenMode(childState.menuBarManager, remote: remote)
        #expect(!manager.isZenModeActive)
    }

    @Test("The Visibility page's share of the link is on both sides")
    func registered() {
        let appState = AppState()
        #expect(SettingsLinkFeatures.app(appState).contains { $0.statuses[Link.zenMode] != nil && $0.commands[Link.turnOffZenMode] != nil })
        #expect(SettingsLinkFeatures.child(appState).contains { $0.statuses[Link.zenMode] != nil })
    }
}
