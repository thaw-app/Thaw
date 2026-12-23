//
//  NativeMenuBarLaterInputTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Synchronization
import Testing
@testable import Thaw

private final class InputCounts: Sendable {
    private let counts = Mutex<[CGEventType: UInt32]>([:])

    func record(_ type: CGEventType) {
        counts.withLock { $0[type, default: 0] &+= 1 }
    }

    func count(_ type: CGEventType) -> UInt32 {
        counts.withLock { $0[type, default: 0] }
    }
}

@Suite("Input after a native menu bar click")
struct NativeMenuBarLaterInputTests {
    @Test("No later input keeps the recovery")
    func noInput() {
        let counts = InputCounts()
        let input = NativeMenuBarLaterInput { counts.count($0) }
        #expect(!input.hasArrived)
    }

    @Test("A later key, right or other press cancels the recovery", arguments: [
        CGEventType.keyDown, .rightMouseDown, .otherMouseDown,
    ])
    func laterPress(type: CGEventType) {
        let counts = InputCounts()
        let input = NativeMenuBarLaterInput { counts.count($0) }
        counts.record(type)
        #expect(input.hasArrived)
    }

    @Test("Input from before the click does not cancel the recovery")
    func earlierInput() {
        let counts = InputCounts()
        counts.record(.keyDown)
        counts.record(.rightMouseDown)
        counts.record(.otherMouseDown)
        let input = NativeMenuBarLaterInput { counts.count($0) }
        #expect(!input.hasArrived)
    }

    @Test("The active tap holds only the left button")
    @MainActor
    func activeTapTypes() {
        #expect(NativeMenuBarInput.tapTypes == [.leftMouseDown, .leftMouseDragged, .leftMouseUp])
    }
}
