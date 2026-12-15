//
//  NativeOverflowPresenceTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

@MainActor
@Suite("macOS's overflow is tracked per display for Settings")
struct NativeOverflowPresenceTests {
    @Test("Only connected displays the engine reports count, and the answer follows the engine")
    func followsTheEngine() {
        let presence = NativeOverflowPresence()
        var active: Set<CGDirectDisplayID> = [1, 9]
        presence.refresh(displays: [1, 2]) { active.contains($0) }
        #expect(presence.displayIDs == [1])
        #expect(presence.since(on: 1) != nil)
        #expect(presence.since(on: 2) == nil)
        #expect(presence.since(on: 9) == nil)
        presence.refresh(displays: [1, 2]) { active.contains($0) }
        #expect(presence.displayIDs == [1])

        active = []
        presence.refresh(displays: [1, 2]) { active.contains($0) }
        #expect(presence.since(on: 1) == nil)
    }

    @Test("The time an arrow appeared holds while it stays, and starts over once it has gone")
    func keepsWhenItAppeared() {
        let presence = NativeOverflowPresence()
        let first = ContinuousClock.now
        presence.refresh(displays: [1, 2], now: first) { $0 == 1 }
        presence.refresh(displays: [1, 2], now: first + .seconds(5)) { _ in true }
        #expect(presence.since(on: 1) == first)
        #expect(presence.since(on: 2) == first + .seconds(5))

        presence.refresh(displays: [1, 2], now: first + .seconds(6)) { $0 == 2 }
        presence.refresh(displays: [1, 2], now: first + .seconds(7)) { _ in true }
        #expect(presence.since(on: 1) == first + .seconds(7))
        #expect(presence.since(on: 2) == first + .seconds(5))
    }

    @Test("No display means no overflow")
    func noDisplay() {
        let presence = NativeOverflowPresence()
        presence.refresh(displays: [1]) { _ in true }
        #expect(presence.since(on: nil) == nil)
    }

    @Test("A refresh copies the section controller's answer, and nothing reads as overflowing before setup")
    func controllerRefreshes() {
        let presence = NativeOverflowPresence()
        presence.refresh(displays: [CGMainDisplayID()]) { _ in true }
        #expect(!presence.displayIDs.isEmpty, "seeded directly, so only the controller's answer can clear it")
        presence.refresh(displays: [CGMainDisplayID()], from: InertSectionController())
        #expect(presence.displayIDs.isEmpty)
    }
}
