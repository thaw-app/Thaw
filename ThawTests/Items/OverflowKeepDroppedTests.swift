//
//  OverflowKeepDroppedTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

/// Field 03:26: Layout drops saved Visible as 18 entries without Control Center and the clock.
@Suite("A Visible commit keeps the entries it left out")
struct OverflowKeepDroppedTests {
    private static let cc = "com.apple.MenuBarAgent:com.apple.menuextra.controlcenter"
    private static let clock = "com.apple.MenuBarAgent:com.apple.menuextra.clock"
    private static let pill = "com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel"
    private static let micPill = "com.apple.MenuBarAgent:av-module-pill-7E57AEA0"
    private static let apps = [
        "com.stonerl.Thaw:Thaw.ControlItem.Visible", "com.bjango.istatmenus.status:com.bjango.istatmenus.cpu",
        "com.bjango.istatmenus.status:com.bjango.istatmenus.sensors", "com.1password.1password:Item-0",
        "com.superduper.superwhisper:Item-0", "com.apphousekitchen.aldente-pro:Item-0",
        "com.apple.systemuiserver:com.apple.menuextra.TimeMachine",
    ]

    private static func isPill(_ id: String) -> Bool {
        id.contains("pill")
    }

    private func keep(previous: [String], committed: [String], elsewhere: Set<String> = []) -> [String] {
        OverflowLaneOrder.keepingDropped(previous: previous, committed: committed, elsewhere: elsewhere, isTransient: Self.isPill)
    }

    @Test("The field case: Control Center and the clock come back at the end, in place")
    func clockAndControlCenterReturn() {
        let previous = Self.apps + [Self.cc, Self.clock]
        let committed = [Self.apps[1], Self.apps[2], Self.apps[0]] + Array(Self.apps[3...])
        let kept = keep(previous: previous, committed: committed)
        #expect(kept == committed + [Self.cc, Self.clock])
    }

    @Test("Live Activity pills left out stay out, since they are not part of the saved order")
    func pillsStayOut() {
        let previous = [Self.pill, Self.micPill] + Self.apps + [Self.cc, Self.clock]
        let committed = Self.apps
        #expect(keep(previous: previous, committed: committed) == Self.apps + [Self.cc, Self.clock])
    }

    @Test("An entry moved to Hidden is not brought back")
    func movedElsewhereStays() {
        let previous = Self.apps + [Self.clock]
        let committed = Array(Self.apps.dropLast()) + [Self.clock]
        let hidden: Set<String> = [Self.apps.last!]
        #expect(keep(previous: previous, committed: committed, elsewhere: hidden) == committed)
    }

    @Test("Nothing dropped: the committed order is returned untouched, so a second pass is a no-op")
    func idempotent() {
        let previous = Self.apps + [Self.cc, Self.clock]
        let once = keep(previous: previous, committed: Self.apps)
        #expect(keep(previous: previous, committed: once) == once)
        #expect(keep(previous: Self.apps, committed: Self.apps) == Self.apps)
    }

    @Test("A reorder is kept as the user made it, and the dropped entries stay after the item that preceded them")
    func reorderSurvives() {
        let previous = Self.apps + [Self.cc, Self.clock]
        var reordered = Self.apps
        reordered.swapAt(1, 3)
        #expect(OverflowLaneOrder.keepingDropped(previous: previous, committed: reordered, elsewhere: [], isTransient: Self.isPill) == reordered + [Self.cc, Self.clock])
    }

    @Test("Moving an item in the Thaw Bar leaves the apps that are not running where they were")
    func closedAppsKeepTheirPlaces() {
        let previous = ["droppy:d", "vlc:v", "player:p", "tailscale:t", "cleanshot:c", "teams:m"]
        let placed = OverflowLaneOrder.keepingPlaces(
            ofUnlistedIn: previous,
            committed: ["droppy:d", "cleanshot:c", "tailscale:t", "vlc:v", "player:p", "teams:m"],
            listed: ["droppy:d", "cleanshot:c", "tailscale:t"]
        )
        #expect(placed.filter { $0 != "teams:m" } == ["droppy:d", "vlc:v", "player:p", "cleanshot:c", "tailscale:t"])
        #expect(Set(placed) == Set(previous))
    }

    @Test("An item that went to another section stays gone")
    func movedAwayStaysAway() {
        let placed = OverflowLaneOrder.keepingPlaces(ofUnlistedIn: ["a:a", "b:b", "c:c"], committed: ["a:a", "c:c"], listed: ["a:a"])
        #expect(placed == ["a:a", "c:c"])
    }
}
