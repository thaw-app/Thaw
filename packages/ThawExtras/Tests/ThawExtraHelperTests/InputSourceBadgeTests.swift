//
//  InputSourceBadgeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import ThawExtraHelper

@Suite("Input menu badge")
struct InputSourceBadgeTests {
    @Test("A layout shows its short label, with the second letter only when another enabled layout shares it")
    func badgeText() {
        #expect(InputSourceBadge.text(primary: "TR", secondary: "Q", enabledPrimaries: ["TR", "US"]) == "TR")
        #expect(InputSourceBadge.text(primary: "TR", secondary: "Q", enabledPrimaries: ["TR", "TR"]) == "TRQ")
        #expect(InputSourceBadge.text(primary: "DV", secondary: nil, enabledPrimaries: ["DV", "DV"]) == "DV")
        #expect(InputSourceBadge.text(primary: nil, secondary: "Q", enabledPrimaries: []) == nil)
    }

    @MainActor
    @Test("The badge is a template image that fits the menu bar")
    func badgeImage() {
        let image = InputSourceBadge.image(for: "TR")
        #expect(image.isTemplate)
        #expect(image.size.height == 15)
        #expect(image.size.width >= 18)
    }
}
