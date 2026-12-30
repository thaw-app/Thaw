//
//  RevealRoomNeededTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

/// `need` and `free` in points, with the width of each app on the bar known.
@Suite("Reveal room: no more apps leave than the clicked item needs")
struct RevealRoomNeededTests {
    private static let bar = ["com.example.one:a", "com.example.two:a", "com.example.wide:a", "com.example.wide:b", "com.apple.example:a"]
    private static let widths: [String: CGFloat] = [
        "com.example.one": 28, "com.example.two": 37, "com.example.wide": 263, "com.apple.example": 90,
    ]
    private static let all: Set = ["com.example.one:a", "com.example.two:a", "com.example.wide:a", "com.example.wide:b"]

    private func leaving(
        need: CGFloat = 56, free: CGFloat, arrowUp: Bool = false, widths: [String: CGFloat] = Self.widths, clicked: String = "com.example.clicked"
    ) -> Set<String> {
        RevealRoomPlan.switchedOff(
            drawnVisible: Self.bar, clickedApp: clicked, concealed: [],
            room: .init(need: need, free: free, arrowUp: arrowUp, widths: widths)
        )
    }

    @Test("An item that fits, even exactly, moves nothing")
    func fits() {
        #expect(leaving(free: 82.5).isEmpty)
        #expect(leaving(free: 56).isEmpty)
    }

    @Test("One app leaves when that is enough, and it is the narrowest that is")
    func oneIsEnough() {
        #expect(leaving(free: 36) == ["com.example.one:a"])
        #expect(leaving(free: 21) == ["com.example.two:a"])
        #expect(leaving(free: 0) == ["com.example.wide:a", "com.example.wide:b"], "an app leaves with all its items")
    }

    @Test("When no single app is enough, all of them leave")
    func noneIsEnough() {
        #expect(leaving(need: 400, free: 80) == Self.all)
    }

    @Test("With the arrow up, or the widths unknown, all of them leave")
    func roomIsNotKnown() {
        #expect(leaving(free: 50, arrowUp: true) == Self.all)
        #expect(leaving(free: 50, widths: [:]) == Self.all)
    }

    @Test("Apple's items and the clicked app never leave")
    func neverLeave() {
        #expect(leaving(need: 270, free: 0, arrowUp: true, clicked: "com.example.wide") == ["com.example.one:a", "com.example.two:a"])
        // Apple's 90 points alone would be enough here.
        #expect(leaving(need: 90, free: 10, clicked: "com.example.wide") == ["com.example.one:a", "com.example.two:a"])
    }
}
