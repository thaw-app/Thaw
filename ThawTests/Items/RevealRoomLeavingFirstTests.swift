//
//  RevealRoomLeavingFirstTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

/// Apps set to hide when there is no room, when a clicked item needs some.
@Suite("Reveal room: marked apps leave first")
struct RevealRoomLeavingFirstTests {
    private static let bar = [
        "com.example.one:a", "com.example.two:a", "com.example.three:a", "com.example.wide:a", "com.example.wide:b", "com.apple.example:a",
    ]
    private static let widths: [String: CGFloat] = [
        "com.example.one": 28, "com.example.two": 37, "com.example.three": 38, "com.example.wide": 263, "com.apple.example": 90,
    ]
    private static let wide: Set = ["com.example.wide:a", "com.example.wide:b"]
    private static let all = wide.union(["com.example.one:a", "com.example.two:a", "com.example.three:a"])

    private func leaving(
        free: CGFloat, isRoomCertain: Bool = true, marked: Set<String> = ["com.example.wide"], concealed: Set<String> = [], arrowUp: Bool = false
    ) -> Set<String> {
        RevealRoomPlan.switchedOff(
            drawnVisible: Self.bar, clickedApp: "com.example.clicked", concealed: concealed,
            room: .init(need: 58, free: free, arrowUp: arrowUp, widths: Self.widths, isRoomCertain: isRoomCertain),
            leavingFirst: marked
        )
    }

    @Test("A marked app leaves in place of a narrower one, and only when something has to")
    func markedLeavesFirst() {
        #expect(leaving(free: 42.5) == Self.wide)
        #expect(leaving(free: 42.5, marked: []) == ["com.example.one:a"])
        #expect(leaving(free: 82).isEmpty)
    }

    @Test("Of two marked apps one leaves when it is enough, and both when both are needed")
    func twoMarked() {
        #expect(leaving(free: 25, marked: ["com.example.two", "com.example.wide"]) == ["com.example.two:a"])
        #expect(leaving(free: 0, marked: ["com.example.one", "com.example.two"]) == ["com.example.one:a", "com.example.two:a"])
    }

    @Test("When the marked ones are not enough, the narrowest other that is leaves with them")
    func markedIsNotEnough() {
        #expect(leaving(free: 0, marked: ["com.example.one"]) == ["com.example.one:a", "com.example.two:a"])
    }

    @Test("While others are still coming back a marked app may be enough, and an unmarked one is not relied on")
    func othersComingBack() {
        #expect(leaving(free: 0, isRoomCertain: false) == Self.wide)
        #expect(leaving(free: 0, isRoomCertain: false, marked: []) == Self.all)
        #expect(leaving(free: 0, isRoomCertain: false, marked: ["com.example.one"]) == Self.all)
    }

    @Test("A marked app that is hidden already makes no room, and with the arrow up all leave")
    func markedMakesNoDifference() {
        #expect(leaving(free: 42.5, concealed: Self.wide) == ["com.example.one:a"])
        #expect(leaving(free: 0, arrowUp: true) == Self.all)
    }
}
