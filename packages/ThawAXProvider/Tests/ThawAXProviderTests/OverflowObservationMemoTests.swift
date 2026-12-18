//
//  OverflowObservationMemoTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
import ThawAXCore
@testable import ThawAXProvider

/// The full read and the item walk overlap while they answer whether a bar overflows.
/// The answer whose read began last must stand, whichever arrives last.
@Suite("Overflow observation memo")
struct OverflowObservationMemoTests {
    private static let arrow = CGRect(x: 994.5, y: 1, width: 18, height: 30)
    private static let moved = CGRect(x: 937.5, y: 1, width: 18, height: 30)
    private let start = ContinuousClock.now

    private func at(_ milliseconds: Int) -> ContinuousClock.Instant {
        start + .milliseconds(milliseconds)
    }

    /// A full read that began at milliseconds and found observation; returns the answer that stands.
    @discardableResult
    private func fullRead(
        _ observation: NativeOverflowObservation, at milliseconds: Int, on display: CGDirectDisplayID
    ) -> NativeOverflowObservation {
        MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: at(milliseconds)) { observation }
    }

    private func sighting(_ frame: CGRect, at milliseconds: Int, on display: CGDirectDisplayID) {
        MenuBarItemAXProvider.recordWalkedNativeOverflow(at: frame, readAt: at(milliseconds), on: display)
    }

    private func frames(on display: CGDirectDisplayID?, at milliseconds: Int) -> [CGRect] {
        MenuBarItemAXProvider.nativeOverflowControlFramesCachedOnly(on: display, now: at(milliseconds))
    }

    /// 2026-12-15: a read taken while the Space changed found no arrow, and the item walk saw it 137 ms later.
    @Test("An arrow the item walk finds replaces an earlier absence")
    func sightingReplacesAbsence() {
        let display = CGDirectDisplayID.max - 60
        fullRead(.absent, at: 0, on: display)
        sighting(Self.arrow, at: 137, on: display)

        #expect(frames(on: display, at: 137) == [Self.arrow])
    }

    @Test("A read that began before the sighting can't take it back, and reports the sighting")
    func earlierReadArrivingLateIsDropped() {
        let display = CGDirectDisplayID.max - 61
        sighting(Self.arrow, at: 100, on: display)

        #expect(fullRead(.absent, at: 50, on: display) == .present([Self.arrow]))
        #expect(MenuBarItemAXProvider.nativeOverflowObservationCachedOnly(on: display) == .present([Self.arrow]))
    }

    @Test("A read that began after the sighting retires the arrow")
    func laterAbsenceStands() {
        let display = CGDirectDisplayID.max - 62
        sighting(Self.arrow, at: 100, on: display)
        fullRead(.absent, at: 200, on: display)

        #expect(MenuBarItemAXProvider.nativeOverflowObservationCachedOnly(on: display) == .absent)
        #expect(frames(on: display, at: 200).isEmpty)
    }

    @Test("A sighting from a read that began before an absence can't bring the arrow back")
    func earlierSightingArrivingLateIsDropped() {
        let display = CGDirectDisplayID.max - 63
        fullRead(.absent, at: 100, on: display)
        sighting(Self.arrow, at: 50, on: display)

        #expect(MenuBarItemAXProvider.nativeOverflowObservationCachedOnly(on: display) == .absent)
    }

    @Test("Finding a listed arrow again keeps the other frames; an arrow that moved replaces them")
    func sightingOfAKnownArrow() {
        let display = CGDirectDisplayID.max - 64
        fullRead(.present([Self.arrow, Self.moved]), at: 0, on: display)
        sighting(Self.arrow.offsetBy(dx: 0.2, dy: 0), at: 10, on: display)
        #expect(frames(on: display, at: 10) == [Self.arrow, Self.moved])

        fullRead(.present([Self.arrow]), at: 300, on: display)
        sighting(Self.moved, at: 310, on: display)
        #expect(frames(on: display, at: 310) == [Self.moved])
    }

    @Test("Displays answer for themselves, and together when none is named")
    func displaysAreSeparate() {
        let sighted = CGDirectDisplayID.max - 65
        let empty = CGDirectDisplayID.max - 66
        let frame = Self.arrow.offsetBy(dx: 300, dy: 0)
        sighting(frame, at: 0, on: sighted)
        fullRead(.absent, at: 0, on: empty)

        #expect(frames(on: empty, at: 0).isEmpty)
        #expect(frames(on: nil, at: 0).contains(frame))
        #expect(MenuBarItemAXProvider.nativeOverflowObservationCachedOnly(on: CGDirectDisplayID.max - 67) == .unavailable)
    }

    @Test("A sighting doesn't make the answer recent, so the read that can drop an old frame still runs")
    func sightingDoesNotCountAsAFullRead() {
        let display = CGDirectDisplayID.max - 68
        fullRead(.present([Self.arrow, Self.moved]), at: 0, on: display)
        sighting(Self.arrow, at: 100, on: display)
        var didRead = false
        let answer = MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: at(300)) {
            didRead = true
            return .present([Self.arrow])
        }
        #expect(didRead)
        #expect(answer == .present([Self.arrow]))

        let sightedOnly = CGDirectDisplayID.max - 69
        sighting(Self.arrow, at: 0, on: sightedOnly)
        didRead = false
        _ = MenuBarItemAXProvider.nativeOverflowObservation(on: sightedOnly, now: at(10)) {
            didRead = true
            return .present([Self.arrow])
        }
        #expect(didRead)

        // Within a full read's lifetime, the answer handed out is the one that stands, sighting included.
        fullRead(.absent, at: 700, on: display)
        sighting(Self.arrow, at: 800, on: display)
        let reused = MenuBarItemAXProvider.nativeOverflowObservation(on: display, now: at(900)) {
            Issue.record("The full read ran again within its lifetime")
            return .absent
        }
        #expect(reused == .present([Self.arrow]))
    }

    @Test("Only the visible neighbours of the arrows take clicks, and never as the arrows themselves")
    func nativeOverflowItemClicks() {
        let display = CGDirectDisplayID.max - 72
        func item(_ x: CGFloat, _ width: CGFloat, _ identifier: String? = nil) -> MenuBarAgentWindow.Entry {
            .init(ownerPID: 100, frame: CGRect(x: x, y: 0, width: width, height: 56), agentIdentifier: identifier)
        }
        let icon = item(1707, 44)
        let activity = item(1694, 49, "live-activity-pill-recording")
        let folded = item(1758, 18, "menu-bar-overflow-indicator")
        let expanded = item(1758, 18, "menu-bar-overflow-indicator-expanded")
        func record(_ control: MenuBarAgentWindow.Entry, atTime time: Int) {
            MenuBarItemAXProvider.recordPlacedNativeOverflow(in: [icon, activity, control], on: display, readAt: at(time))
        }
        func takesClick(_ x: CGFloat, after time: Int) -> Bool {
            let point = CGPoint(x: x, y: 28)
            return MenuBarItemAXProvider.nativeOverflowHitBounds(on: display, now: at(time)).contains { $0.contains(point) }
        }

        record(folded, atTime: 0)
        #expect(takesClick(1701, after: 0))
        #expect(!takesClick(1747, after: 0))
        record(expanded, atTime: 30)
        record(folded, atTime: 20)
        #expect(!takesClick(1701, after: 30))
        #expect(takesClick(1729, after: 30))
        #expect(takesClick(1747, after: 30))
        #expect(!takesClick(1754, after: 30))
        #expect(takesClick(1767, after: 30))
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: CGPoint(x: 1729, y: 28), now: at(30)) == nil)

        sighting(expanded.frame, at: 150, on: display)
        #expect(takesClick(1747, after: 354))
        #expect(!takesClick(1747, after: 355))
        #expect(takesClick(1767, after: 355))
        record(folded, atTime: 400)
        #expect(!takesClick(1747, after: 400))
        #expect(takesClick(1701, after: 400))
    }

    @Test("A sighting never confirms a click target or renews the window's")
    func sightingDoesNotConfirmAClick() {
        let display = CGDirectDisplayID.max - 70
        let frame = CGRect(x: 2216, y: 1, width: 18, height: 53)
        let click = CGPoint(x: frame.midX, y: frame.midY)
        let button = MenuBarAgentWindow.Entry(ownerPID: 100, frame: frame, isOverflowIndicator: true)
        MenuBarItemAXProvider.recordPlacedNativeOverflow(in: [button], on: display, readAt: at(0))
        sighting(frame, at: 100, on: display)

        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: at(324))?.frame == frame)
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: click, now: at(325)) == nil)
        #expect(MenuBarItemAXProvider.nativeOverflowHitBounds(on: display, now: at(424)) == [frame])
        #expect(MenuBarItemAXProvider.nativeOverflowHitBounds(on: display, now: at(425)).isEmpty)

        let sightedOnly = CGDirectDisplayID.max - 71
        let elsewhere = frame.offsetBy(dx: 300, dy: 0)
        sighting(elsewhere, at: 0, on: sightedOnly)
        #expect(MenuBarItemAXProvider.placedNativeOverflowControl(at: CGPoint(x: elsewhere.midX, y: elsewhere.midY), now: at(10)) == nil)
    }
}
