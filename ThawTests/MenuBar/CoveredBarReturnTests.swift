//
//  CoveredBarReturnTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw
import ThawAXCore

/// iStat Menus with five items in Visible, beside others, while a hidden app is shown beneath the cover.
@Suite("When the still over the menu bar may go")
struct CoveredBarReturnTests {
    private static let apple: pid_t = 1, thaw: pid_t = 2, istat: pid_t = 5, password: pid_t = 6, hidden: pid_t = 7, new: pid_t = 8
    private let before: [pid_t] = [Self.thaw] + Array(repeating: Self.istat, count: 5) + [Self.password]

    private func entries(_ owners: [pid_t], arrow: Bool = false) -> [MenuBarAgentWindow.Entry] {
        let drawn = owners.enumerated().map { index, owner in
            MenuBarAgentWindow.Entry(ownerPID: owner, frame: CGRect(x: 1000 + CGFloat(index) * 30, y: 0, width: 28, height: 33))
        }
        let indicator = MenuBarAgentWindow.Entry(ownerPID: Self.apple, frame: CGRect(x: 980, y: 0, width: 12, height: 33), isOverflowIndicator: true)
        return drawn + (arrow ? [indicator] : [])
    }

    private func reading(_ now: [pid_t], arrow: Bool = false, away: Set<pid_t> = [istat, password], running: Set<pid_t>? = nil) throws -> CoveredBarLayout.Reading {
        let layout = try #require(CoveredBarLayout(
            entries: entries(before),
            laneLeadingEdge: 965,
            bar: CGRect(x: 0, y: 0, width: 1728, height: 33),
            isMovable: { $0 != Self.apple }
        ))
        return layout.reading(
            of: entries(now, arrow: arrow),
            isMovable: { $0 != Self.apple },
            isRunning: { running?.contains($0) ?? true },
            wasShown: { $0 == Self.hidden },
            wasAway: away.contains
        )
    }

    private func items(_ count: Int) -> [pid_t] {
        Array(repeating: Self.istat, count: count)
    }

    @Test("An item that is new holds nothing up, wherever it is and whichever app it is from")
    func newItems() throws {
        #expect(try reading(before).standing == .whole)
        #expect(try reading([Self.new] + before).standing == .whole)
        #expect(try reading([Self.thaw] + items(2) + [Self.new] + items(3) + [Self.password]).standing == .whole)
        #expect(try reading([Self.thaw] + items(6) + [Self.password]).standing == .whole)
        #expect(try reading([Self.thaw] + items(5) + [Self.password, Self.password]).standing == .whole)
    }

    @Test("A hidden app the cover shows holds it up until it is gone, though all else is back")
    func stillShown() throws {
        #expect(try reading(before + [Self.hidden]).standing == .changing)
        #expect(try reading([Self.thaw, Self.hidden]).standing == .changing)
        #expect(CoveredBarLayout.Standing.changing.settle == nil)
    }

    @Test("Items out of order hold it up, also when one is new or missing")
    func order() throws {
        #expect(try reading([Self.thaw, Self.password] + items(5)).standing == .changing)
        #expect(try reading([Self.new, Self.thaw, Self.password] + items(5)).standing == .changing)
        #expect(try reading([Self.thaw] + items(3) + [Self.password] + items(1)).standing == .changing)
    }

    @Test("One of five items removed by its running app waits only a moment, and an app still away longer")
    func missing() throws {
        #expect(try reading([Self.thaw] + items(4) + [Self.password]).standing == .partly)
        #expect(try reading([Self.thaw] + items(4) + [Self.password, Self.new]).standing == .partly)
        #expect(try reading([Self.thaw, Self.password]).standing == .waiting)
        // It never made room, so it is not on its way back.
        #expect(try reading([Self.thaw, Self.password], away: []).standing == .partly)
        #expect(try reading([Self.thaw, Self.password], running: [Self.thaw, Self.password]).standing == .whole)
        #expect(try reading(before + [Self.new], arrow: true).standing == .waiting)
        #expect(try reading([]).standing == .changing, "a bar with nothing on it is being laid out anew")
    }

    /// Whether each look, at its time in milliseconds, says the bar is back.
    private func verdicts(_ looks: [(owners: [pid_t]?, at: Int)]) throws -> [Bool] {
        let start = SuspendingClock.now
        var progress = CoveredBarReturn()
        return try looks.map { look in
            let reading = try look.owners.map { try reading($0) }
            return progress.isOver(reading, at: start + .milliseconds(look.at))
        }
    }

    @Test("It takes two looks alike, and with something missing the bar has to stand still for a while")
    func settling() throws {
        let added = before + [Self.new]
        #expect(try verdicts([(added, 0), (added, 40)]) == [false, true])
        #expect(try verdicts([(before, 0), (added, 150), (added, 300)]) == [false, false, true])

        // The items come back one by one, so the wait starts over with each.
        let returning = (1 ... 4).map { count in (owners: [Self.thaw] + items(count) + [Self.password], at: count * 1000) }
        let four = returning[3].owners
        #expect(try verdicts(returning + [(four, 5400), (four, 5500)]) == [false, false, false, false, false, true])

        let away = [Self.thaw, Self.password]
        #expect(try verdicts([(away, 0), (away, 2900), (away, 3000)]) == [false, false, true])
        let shown = before + [Self.hidden]
        #expect(try verdicts([(shown, 0), (shown, 7000)]) == [false, false])
    }

    @Test("A bar that can't be read says nothing, and the two looks start over")
    func unreadable() throws {
        #expect(try verdicts([(before, 0), (nil, 150), (nil, 300), (before, 450), (before, 600)]) == [false, false, false, false, true])
    }
}
