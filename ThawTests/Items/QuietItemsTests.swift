//
//  QuietItemsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@MainActor
@Suite("Items that show nothing for a click or a press")
struct QuietItemsTests {
    private let identity = OpenMethodIdentity(key: "com.example.one:Item-0", appVersion: "12")

    private func attempts(_ quiet: QuietItems, learned: ConcealedItemOpenMethod? = nil) -> [[ConcealedItemOpenMethod]] {
        ConcealedItemOpenMethod.openAttempts(for: .left, learned: learned, clicksForReal: true, mayIgnoreClick: true, staysQuiet: quiet.contains(identity))
    }

    @Test("Once the click and the press after it both showed nothing, only the click is sent")
    func bothQuiet() {
        let quiet = QuietItems()
        #expect(attempts(quiet) == [[.revealAndClick], [.pressInPlace]])
        quiet.note(clickReacted: false, pressReacted: false, for: identity)
        #expect(attempts(quiet) == [[.revealAndClick]])
        #expect(attempts(quiet, learned: .pressInPlace) == [[.revealAndClick]])
        #expect(!quiet.contains(OpenMethodIdentity(key: identity.key, appVersion: "13")))
    }

    @Test("A click or press that did not go out, or one that opened the item, keeps the press", arguments: [
        (nil, false), (false, nil), (true, nil), (false, true),
    ] as [(Bool?, Bool?)])
    func keepsThePress(clickReacted: Bool?, pressReacted: Bool?) {
        let quiet = QuietItems()
        quiet.note(clickReacted: clickReacted, pressReacted: pressReacted, for: identity)
        #expect(attempts(quiet) == [[.revealAndClick], [.pressInPlace]])
    }
}
