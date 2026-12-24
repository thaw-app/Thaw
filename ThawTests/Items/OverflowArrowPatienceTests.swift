//
//  OverflowArrowPatienceTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

@Suite("Acting on macOS's arrow when nothing else does")
struct OverflowArrowPatienceTests {
    /// Looks every three seconds, as the watch does, and lists when it asked.
    private func asks(for seconds: Int, isUp: (Int) -> Bool, isBusy: (Int) -> Bool = { _ in false }) -> [(time: Int, step: OverflowArrowPatience.Step)] {
        let start = ContinuousClock.now
        var patience = OverflowArrowPatience()
        return stride(from: 0, through: seconds, by: 3).compactMap { time in
            let step = patience.step(isUp: isUp(time), isBusy: isBusy(time), at: start + .seconds(time))
            return step == .wait ? nil : (time, step)
        }
    }

    @Test("An arrow that stays is asked about again and again, and insisted on after one try")
    func stays() {
        let result = asks(for: 40) { _ in true }
        #expect(result.map(\.time) == [9, 15, 21, 27, 33, 39])
        #expect(result.map(\.step) == [.ask, .insist, .insist, .insist, .insist, .insist])
    }

    @Test("One that passes, as after a launch or a wide timer, is left alone")
    func passes() {
        #expect(asks(for: 60) { $0 % 12 < 7 }.isEmpty)
    }

    @Test("Nothing is asked while a hidden item is open, and the wait starts over after it")
    func busy() {
        #expect(asks(for: 30, isUp: { _ in true }, isBusy: { $0 < 18 }).map(\.time) == [27])
    }

    @Test("A bar too full for any plan is asked about once a minute")
    func hopeless() {
        #expect(asks(for: 200) { _ in true }.map(\.time) == [9, 15, 21, 27, 33, 39, 99, 159])
    }
}
