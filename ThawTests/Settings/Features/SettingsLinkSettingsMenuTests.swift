//
//  SettingsLinkSettingsMenuTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// The Settings window's More menu across the app and its settings process.
@Suite("Settings process link, More menu", .serialized, .scratchDefaults)
@MainActor
struct SettingsLinkSettingsMenuTests {
    private typealias Link = SettingsMenuLink

    private let sent = SettingsLinkOutbox()

    @Test("The menu shows the app's swap and Zen Mode state in the settings process")
    func stateReachesTheMenu() throws {
        var appSide = Link.State()
        let app = Link.app(state: { appSide }, toggleSwap: {}, toggleZenMode: {})
        let mirror = Link.Mirror()
        let child = Link.child(mirror)
        let menuBar = MenuBarManager()
        #expect(Link.state(of: menuBar, remote: sent.remote, mirror: mirror) == nil, "Before the app's first status, the menu has no state to show")

        appSide = Link.State(isSwapped: true, isZenModeActive: true)
        try child.statuses[Link.state]?(#require(app.statuses[Link.state]?()))
        #expect(Link.state(of: menuBar, remote: sent.remote, mirror: mirror) == appSide)
        #expect(Link.state(of: menuBar, remote: nil, mirror: mirror) == Link.State(), "in the app, the menu reads the app's own manager")

        child.statuses[Link.state]?(Data("not a state".utf8))
        #expect(mirror.state == appSide, "A payload that can't be read changes nothing")
    }

    @Test("From the settings process the menu has the app swap and use Zen Mode; in the app it does so at once")
    func commandsRunInTheApp() {
        var ran = [String]()
        Link.perform(Link.toggleSwap, remote: sent.remote) { ran.append("swap here") }
        Link.perform(Link.toggleZenMode, remote: sent.remote) { ran.append("zen here") }
        #expect(ran.isEmpty, "The settings process's own manager never starts, so nothing runs there")

        let app = Link.app(state: { nil }, toggleSwap: { ran.append("swap") }, toggleZenMode: { ran.append("zen") })
        for case let .command(name, payload) in sent.messages {
            app.commands[name]?(payload)
        }
        #expect(ran == ["swap", "zen"])

        Link.perform(Link.toggleSwap, remote: nil) { ran.append("swap here") }
        #expect(ran.last == "swap here")
        #expect(sent.messages.count == 2)
    }
}
