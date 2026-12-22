//
//  TrailingSiriLayoutTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
struct TrailingSiriLayoutTests {
    private func item(_ tag: MenuBarItemTag, x: CGFloat, onScreen: Bool = true) -> MenuBarItem {
        ItemsFixture.item(tag.title, tag: tag, x: x, y: 3, width: 20, ownerPID: 1, sourcePID: 1, isOnScreen: onScreen)
    }

    /// Saved orders by index into app, Siri, Visible control, Control Center, Clock, as they sit on the bar.
    @Test(
        "The structural plan keeps Siri's saved slot, or where it sits when no order saved one",
        arguments: [
            ([1, 0, 2, 3, 4], [1, 0, 2, 3, 4]),
            ([0, 2, 3, 4], [0, 1, 2, 3, 4]),
            ([], [0, 1, 2, 3, 4]),
        ]
    )
    func structuralPlanPlacesSiri(saved: [Int], expected: [Int]) {
        let bar = [
            item(MenuBarItemTag(namespace: .string("com.example.app"), title: "Item"), x: 100),
            item(.siri, x: 130),
            item(.visibleControlItem, x: 160),
            item(MenuBarItemTag(namespace: .menuBarAgent, title: "ControlCenter"), x: 190),
            item(MenuBarItemTag(namespace: .menuBarAgent, title: "Clock"), x: 220),
        ]

        let plan = ControlOrderRules.structuralVisibleSegment(
            ordinaryVisibleItems: [bar[0], bar[1], bar[3], bar[4]],
            visibleControl: bar[2],
            savedOrder: saved.map { bar[$0].uniqueIdentifier }
        )

        #expect(plan.map(\.uniqueIdentifier) == expected.map { bar[$0].uniqueIdentifier })
    }

    @Test
    func validationAcceptsSiriAnywhereLeftOfTheAnchors() {
        let siri = item(.siri, x: 100)
        let app = item(MenuBarItemTag(namespace: .string("com.example.app"), title: "Item"), x: 130)
        let cc = item(MenuBarItemTag(namespace: .menuBarAgent, title: "ControlCenter"), x: 160)
        let clock = item(MenuBarItemTag(namespace: .menuBarAgent, title: "Clock"), x: 190)
        #expect(ControlOrderRules.anchoredTrailingViolation(in: [siri, app, cc, clock]) == nil)
        #expect(ControlOrderRules.anchoredTrailingViolation(in: [app, siri, cc, clock]) == nil)
    }

    @Test
    func validationRejectsSiriRightOfTheAnchoredGroup() {
        let cc = item(MenuBarItemTag(namespace: .menuBarAgent, title: "ControlCenter"), x: 160)
        let clock = item(MenuBarItemTag(namespace: .menuBarAgent, title: "Clock"), x: 190)
        let siri = item(.siri, x: 220)
        #expect(ControlOrderRules.anchoredTrailingViolation(in: [cc, clock, siri]) != nil)
    }

    @Test
    func validationIgnoresConcealedFramesRightOfTheClock() {
        let cc = item(MenuBarItemTag(namespace: .menuBarAgent, title: "ControlCenter"), x: 160)
        let clock = item(MenuBarItemTag(namespace: .menuBarAgent, title: "Clock"), x: 190)
        let parked = ItemsFixture.item("Item", bundle: "com.example.hidden", x: 300, y: 1140, width: 38, windowID: 2, ownerPID: 2, sourcePID: 2)
        let onBar = item(MenuBarItemTag(namespace: .string("com.example.app"), title: "Item"), x: 300)
        #expect(ControlOrderRules.anchoredTrailingViolation(in: [cc, clock, parked]) == nil)
        #expect(ControlOrderRules.anchoredTrailingViolation(in: [cc, clock, onBar]) != nil)
    }
}
