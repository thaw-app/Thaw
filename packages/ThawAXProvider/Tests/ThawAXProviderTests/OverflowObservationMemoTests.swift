//
//  OverflowObservationMemoTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import ThawAXProvider

/// Two overlapping reads answer whether a bar overflows. The later one must stand, whichever arrives last.
@Suite("Overflow observation memo")
struct OverflowObservationMemoTests {
    private static let arrow = CGRect(x: 994.5, y: 1, width: 18, height: 30)
    private static let moved = CGRect(x: 937.5, y: 1, width: 18, height: 30)
    private let start = ContinuousClock.now
    private var memo = OverflowObservationMemo()

    private func at(_ milliseconds: Int) -> ContinuousClock.Instant {
        start + .milliseconds(milliseconds)
    }

    /// 2026-12-15: a read taken while the Space changed found no arrow, and the item walk saw it 137 ms later.
    @Test("An arrow the item walk finds replaces an earlier absence")
    mutating func sightingReplacesAbsence() {
        memo.record(.absent, readAt: at(0), on: 1)
        memo.noteControl(at: Self.arrow, readAt: at(137), on: 1)

        #expect(memo.frames(on: 1) == [Self.arrow])
    }

    @Test("A read that began before the sighting can't take it back, and reports the sighting")
    mutating func earlierReadArrivingLateIsDropped() {
        memo.noteControl(at: Self.arrow, readAt: at(100), on: 1)
        let standing = memo.record(.absent, readAt: at(50), on: 1)

        #expect(standing == .present([Self.arrow]))
        #expect(memo.observation(on: 1) == .present([Self.arrow]))
    }

    @Test("A read that began after the sighting retires the arrow")
    mutating func laterAbsenceStands() {
        memo.noteControl(at: Self.arrow, readAt: at(100), on: 1)
        memo.record(.absent, readAt: at(200), on: 1)

        #expect(memo.observation(on: 1) == .absent)
        #expect(memo.frames(on: 1).isEmpty)
    }

    @Test("A sighting from a read that began before an absence can't bring the arrow back")
    mutating func earlierSightingArrivingLateIsDropped() {
        memo.record(.absent, readAt: at(100), on: 1)
        memo.noteControl(at: Self.arrow, readAt: at(50), on: 1)

        #expect(memo.observation(on: 1) == .absent)
    }

    @Test("Finding a listed arrow again keeps the other frames; an arrow that moved replaces them")
    mutating func sightingOfAKnownArrow() {
        memo.record(.present([Self.arrow, Self.moved]), readAt: at(0), on: 1)
        memo.noteControl(at: Self.arrow.offsetBy(dx: 0.2, dy: 0), readAt: at(10), on: 1)
        #expect(memo.frames(on: 1) == [Self.arrow, Self.moved])

        memo.record(.present([Self.arrow]), readAt: at(20), on: 1)
        memo.noteControl(at: Self.moved, readAt: at(30), on: 1)
        #expect(memo.frames(on: 1) == [Self.moved])
    }

    @Test("Displays answer for themselves, and together when none is named")
    mutating func displaysAreSeparate() {
        memo.noteControl(at: Self.arrow, readAt: at(0), on: 1)
        memo.record(.absent, readAt: at(0), on: 2)

        #expect(memo.frames(on: 2).isEmpty)
        #expect(memo.frames(on: nil) == [Self.arrow])
        #expect(memo.observation(on: 3) == nil)
    }

    @Test("A sighting doesn't make the answer recent, so the read that can drop an old frame still runs")
    mutating func sightingDoesNotCountAsAFullRead() {
        memo.record(.present([Self.arrow, Self.moved]), readAt: at(0), on: 1)
        memo.noteControl(at: Self.arrow, readAt: at(300), on: 1)
        #expect(memo.observation(on: 1, fullyReadAfter: at(50)) == nil)

        memo.noteControl(at: Self.arrow, readAt: at(300), on: 2)
        #expect(memo.observation(on: 2, fullyReadAfter: at(50)) == nil)

        // Within the window, the answer handed out is the one that stands, sighting included.
        memo.record(.absent, readAt: at(400), on: 1)
        memo.noteControl(at: Self.arrow, readAt: at(500), on: 1)
        #expect(memo.observation(on: 1, fullyReadAfter: at(350)) == .present([Self.arrow]))
    }

    @Test("Only a full read after the given moment counts as recent")
    mutating func recentAnswers() {
        memo.record(.absent, readAt: at(100), on: 1)

        #expect(memo.observation(on: 1, fullyReadAfter: at(50)) == .absent)
        #expect(memo.observation(on: 1, fullyReadAfter: at(100)) == nil)
    }
}
