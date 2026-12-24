//
//  OverflowReturnWatchTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

@Suite("The arrow coming back soon after a return")
struct OverflowReturnWatchTests {
    @Test("Within five seconds it answers the return, once")
    func arrowAnswersAReturn() {
        let start = ContinuousClock.now
        var watch = OverflowReturnWatch()
        watch.note(width: 180, at: start)
        let early = watch.answered(arrowUp: false, at: start + .seconds(1))
        let answered = watch.answered(arrowUp: true, at: start + .milliseconds(2400))
        let again = watch.answered(arrowUp: true, at: start + .seconds(3))
        #expect(early == nil)
        #expect(answered == CGFloat(180))
        #expect(again == nil)
        watch.note(width: 22, at: start)
        let late = watch.answered(arrowUp: true, at: start + .seconds(6))
        #expect(late == nil)
    }

    @Test("Returns made shortly after each other are answered together")
    func returnsAddUp() {
        let start = ContinuousClock.now
        var watch = OverflowReturnWatch()
        watch.note(width: 40, at: start)
        watch.note(width: 30, at: start + .seconds(2))
        let both = watch.answered(arrowUp: true, at: start + .seconds(4))
        #expect(both == CGFloat(70))
        watch.note(width: 40, at: start)
        watch.note(width: 30, at: start + .seconds(8))
        let last = watch.answered(arrowUp: true, at: start + .seconds(9))
        #expect(last == CGFloat(30))
    }
}

@Suite("What overflow conceals and returns as one")
struct OverflowLaneUnitsTests {
    @Test("Units follow the lane, a group is one unit, and the rightmost concealed one comes back first")
    func laneUnits() {
        let units = OverflowLaneUnits.units(
            lane: ["memory", "cpu", "one", "weather", "two"],
            groups: [["memory", "cpu", "weather", "network"]]
        )
        #expect(units == [["memory", "cpu", "weather", "network"], ["one"], ["two"]])
        #expect(OverflowLaneUnits.rightmostConcealedUnit(units) { $0 == "cpu" } == units[0])
        #expect(OverflowLaneUnits.rightmostConcealedUnit(units) { ["cpu", "one"].contains($0) } == ["one"])
        #expect(OverflowLaneUnits.rightmostConcealedUnit(units) { _ in false } == nil)
    }
}
