//
//  LeftClickTapTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Darwin
import Testing
@testable import Thaw

@Suite("Left click tap")
@MainActor
struct LeftClickTapTests {
    private final class FakeFilter: EventFilter {
        private(set) var isEnabled = false
        private(set) var isValid = true

        func start() {
            isEnabled = isValid
        }

        func stop() {
            isEnabled = false
        }

        func ensureRunning() -> Bool {
            start()
            return isEnabled
        }

        func ensureValid() -> Bool {
            isValid
        }

        func invalidate() {
            isValid = false
            isEnabled = false
        }
    }

    private let clicks = FakeFilter()
    private let drags = FakeFilter()

    @Test("Drags are filtered only from a held press to its release")
    func dragsFollowTheHeldPress() {
        let tap = LeftClickTap(clicks: clicks, drags: drags)
        #expect(tap.ensureRunning())
        #expect(tap.isEnabled)
        #expect(!drags.isEnabled, "a drag that starts elsewhere must not wait for Thaw")

        tap.holdsPress = true
        #expect(drags.isEnabled)
        tap.holdsPress = false
        #expect(!drags.isEnabled)
        #expect(tap.isEnabled)
    }

    @Test("A check during a held press brings a lost drag filter back")
    func checkRestoresHeldDrags() {
        let tap = LeftClickTap(clicks: clicks, drags: drags)
        tap.holdsPress = true
        drags.stop()
        tap.ensureRunning()
        #expect(drags.isEnabled)
    }

    @Test("Stopping lets go of a held press, and an invalidated tap can't start again")
    func stopAndInvalidate() {
        let tap = LeftClickTap(clicks: clicks, drags: drags)
        tap.ensureRunning()
        tap.holdsPress = true
        tap.stop()
        #expect(!tap.holdsPress)
        #expect(!clicks.isEnabled && !drags.isEnabled)

        tap.invalidate()
        #expect(!tap.ensureRunning())
        #expect(!drags.isValid)
    }

    @Test("A press whose drags can't be filtered passes through to its release, even past a handler holding an older one")
    func pressNeedsItsDragFilter() throws {
        let gate = PressGate()
        func passes(_ type: CGEventType, canHoldPress: Bool, isReplay: Bool = false) throws -> Bool {
            let event = try #require(CGEvent(source: nil))
            event.type = type
            if isReplay { MenuBarEventReplay.mark(event) }
            return gate.filter(event, canHoldPress: canHoldPress) { _ in nil } === event
        }
        #expect(try passes(.leftMouseDown, canHoldPress: false))
        #expect(try passes(.leftMouseDragged, canHoldPress: true))
        // Thaw's own replayed click must not end the physical one.
        #expect(try passes(.leftMouseDown, canHoldPress: true, isReplay: true))
        #expect(try passes(.leftMouseUp, canHoldPress: true, isReplay: true))
        #expect(try passes(.leftMouseUp, canHoldPress: true))

        #expect(try !passes(.leftMouseDown, canHoldPress: true))
        #expect(try !passes(.leftMouseUp, canHoldPress: false))
    }

    @Test("A tap without its drag filter says it isn't running")
    func reportsLostDragFilter() {
        drags.invalidate()
        #expect(!LeftClickTap(clicks: clicks, drags: drags).ensureRunning())
    }

    @Test("A press that follows a held one brings a lost drag filter back")
    func nextPressRestoresDrags() {
        let tap = LeftClickTap(clicks: clicks, drags: drags)
        tap.holdsPress = true
        drags.stop()
        tap.holdsPress = true
        #expect(drags.isEnabled)
    }

    @Test("Real taps start switched off")
    func realTapsStartOff() {
        let tap = LeftClickTap(label: "leftClickTapTest", location: .pid(getpid())) { $0 }
        defer { tap.invalidate() }
        #expect(!tap.isEnabled)
    }
}
