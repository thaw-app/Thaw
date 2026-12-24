//
//  OverflowPillReservationsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawLayout

/// Field bar, macOS 27.3: a timer pill came and went, and the budget swung by its width with it.
@Suite("Room held for a pill that just left")
struct OverflowPillReservationsTests {
    private static let iStat = "com.bjango.istatmenus.status"
    private let clockAngel = CGRect(x: 988, y: 1, width: 64.5, height: 30)
    private let controls = ControlUIDs(visible: "thaw", hidden: "H", alwaysHidden: "AH")
    private let readouts = ["memory", "network", "cpu", "weather", "sensors"].map { "\(iStat):\(iStat).\($0)" }

    private var lane: [String] {
        readouts + ["thaw", "1password", "superwhisper", "kelvinshift", "dropbox", "wifi", "aldente"]
    }

    private var widths: [String: CGFloat] {
        let measured: [CGFloat] = [24, 24, 64, 46, 22, 23, 22, 31, 28, 26, 22, 30]
        return Dictionary(uniqueKeysWithValues: zip(lane, measured))
    }

    private func plan(_ budget: CGFloat) -> LayoutSolver.NotchOverflowResult {
        LayoutSolver.planNotchOverflow(
            desiredFiltered: lane + ["H", "AH"], unmanagedUIDs: [], controlUIDs: controls, sectionMap: [:],
            uidWidths: widths, availableWidth: budget, groups: MenuBarItemGroupPolicy.GroupSet(groups: [readouts])
        )
    }

    @Test("Pills are held by base identifier, both seats count, and the room lapses after the window")
    func pillIdentity() {
        #expect(OverflowPillReservations.baseIdentifier("com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel:1")
            == "com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel")
        #expect(OverflowPillReservations.baseIdentifier("com.apple.MenuBarAgent:av-module-pill-7E57AEA0-BD99-4C0F-B332-2C6156E2978E")
            == "com.apple.MenuBarAgent:av-module-pill")
        #expect(OverflowPillReservations.baseIdentifier("com.example.app:Item-0") == "com.example.app:Item-0")
        let seat = CGRect(x: 1138.5, y: 1, width: 64.5, height: 30)
        #expect(OverflowPillReservations.coveredWidth([seat, seat]) == CGFloat(64.5))
        #expect(OverflowPillReservations.coveredWidth([seat, seat.offsetBy(dx: 80.5, dy: 0)]) == CGFloat(129))

        let start = ContinuousClock.now
        var pills = OverflowPillReservations()
        let base = "com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel"
        _ = pills.shortfall(present: [(base, seat), (base + ":1", seat.offsetBy(dx: 80.5, dy: 0))], now: start)
        let narrowed = pills.shortfall(present: [(base, seat)], now: start.advanced(by: .seconds(2)))
        let lapsed = pills.shortfall(present: [], now: start.advanced(by: .seconds(11)))
        let after = pills.shortfall(present: [], now: start.advanced(by: .seconds(12)))
        #expect(narrowed == CGFloat(64.5))
        #expect(lapsed == 0)
        #expect(after == 0)
    }

    @Test("A pill leaving a quiet bar asks for one pass when its held room lapses, and that pass returns the unit")
    func heldPillRoomLapsesOnItsOwn() {
        let start = ContinuousClock.now
        var pills = OverflowPillReservations()
        let pill = (identifier: "com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel", bounds: clockAngel)
        let present = pills.shortfall(present: [pill], now: start)
        #expect(present == 0)
        #expect(pills.releaseDelay(now: start) == nil, "a pill on the bar holds nothing back")

        let inside = start.advanced(by: .seconds(3))
        let held = pills.shortfall(present: [], now: inside)
        let delay = pills.releaseDelay(now: inside)
        #expect(held == CGFloat(64.5))
        #expect(delay == .seconds(7) + OverflowPillReservations.releaseMargin)
        let roomy = CGFloat(362 + 30)
        let concealed = plan(roomy - held).overflowUIDs
        #expect(!concealed.isEmpty, "inside the window the held room conceals")

        let after = inside.advanced(by: delay ?? .zero)
        let lapsed = pills.shortfall(present: [], now: after)
        #expect(lapsed == 0)
        #expect(pills.releaseDelay(now: after) == nil, "nothing is held, so no further pass is asked for")
        let returned = plan(roomy - lapsed)
        #expect(returned.overflowUIDs.isEmpty, "the pass the lapse asked for returns the unit")
    }
}
