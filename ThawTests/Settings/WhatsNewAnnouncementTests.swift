//
//  WhatsNewAnnouncementTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import Testing
@testable import Thaw

@MainActor
@Suite("What's New announcement", .serialized, .scratchDefaults)
struct WhatsNewAnnouncementTests {
    @Test("The card sits above the notes of 3.1 releases only", arguments: [
        ("3.1.0-alpha.1", true),
        ("3.1.2", true),
        ("3.0.2", false),
        ("3.10.0", false),
        ("4.1.0", false),
    ])
    func covers(version: String, shown: Bool) {
        #expect(WhatsNewAnnouncement.covers(version) == shown)
    }

    @Test("The card offers the right-click choice, and Try Simple Mode turns it on and opens Settings")
    func trySimpleMode() async throws {
        let general = GeneralSettings()
        general.simpleMode = false
        var opened = 0
        let card = WhatsNewAnnouncement(general: general) { opened += 1 }
        let render = OffscreenRender(card, size: CGSize(width: 640, height: 240))

        #expect(await render.texts(once: "Try Simple Mode").contains("Right-click"))
        try render.press("Try Simple Mode")
        #expect(general.simpleMode)
        #expect(opened == 1)
        #expect(await render.texts(once: "Open Settings").contains("Open Settings"))
    }

    @Test("The card opens the website's page on what Thaw can access")
    func trust() async throws {
        var opened: [URL] = []
        let card = WhatsNewAnnouncement(general: GeneralSettings()) {}
            .environment(\.openURL, OpenURLAction { opened.append($0); return .handled })
        let render = OffscreenRender(card, size: CGSize(width: 640, height: 320))
        let title = "See what \(Constants.displayName) can access"
        _ = await render.texts(once: title)
        try render.press(title)
        #expect(opened == [Constants.trustURL])
    }
}
