//
//  OverflowSlackCheckTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawLayout

/// The held parked deficit shrinks only when the bar measurably has room for a concealed unit.
/// Field geometry, macOS 27.3 on a 1728-point notched display: the lane starts 24 points right of
/// the notch, at 980.5, and the leftmost drawn item sat 34 points past it, so iStat Menus' 180-point
/// group never fits back.
@MainActor
@Suite("A held overflow deficit shrinks by measured slack, not by a timer")
struct OverflowSlackCheckTests {
    private let margin = OverflowReturnHysteresis.margin

    private func capacity(notch: CGRect? = CGRect(x: 771.5, y: 0, width: 185, height: 32), menus: CGRect? = CGRect(x: 0, y: 0, width: 354, height: 24)) -> MenuBarCapacitySnapshot {
        MenuBarCapacitySnapshot(
            displayID: 1, displayBounds: CGRect(x: 0, y: 0, width: 1728, height: 1117), notchFrame: notch,
            applicationMenuFrame: menus, trailingBoundary: 1728, overflowControlBounds: []
        )
    }

    /// The field bar with the arrow down: a pill 34 points past the lane's edge, then the rest.
    private var fieldDrawn: [CGRect] {
        [
            CGRect(x: 1014.5, y: 1, width: 46, height: 30), CGRect(x: 1068.5, y: 1, width: 23, height: 30),
            CGRect(x: 1095.5, y: 1, width: 31, height: 30), CGRect(x: 1489, y: 1, width: 22, height: 30),
            CGRect(x: 1560, y: 1, width: 145, height: 30),
        ]
    }

    @Test("The lane starts right of the notch and its gap, or at the end of the app menus without one")
    func laneEdge() {
        #expect(OverflowSlackCheck.laneLeadingEdge(capacity()) == CGFloat(980.5))
        #expect(OverflowSlackCheck.laneLeadingEdge(capacity(notch: nil)) == CGFloat(354))
        #expect(OverflowSlackCheck.laneLeadingEdge(capacity(menus: CGRect(x: 0, y: 0, width: 1200, height: 24))) == CGFloat(1200))
        #expect(OverflowSlackCheck.laneLeadingEdge(capacity(notch: nil, menus: nil)) == nil)
    }

    @Test("Field geometry leaves 34 points free, so the 180-point group never comes back, pass after pass")
    func fieldNeverLowers() {
        let free = OverflowSlackCheck.freeRoom(drawn: fieldDrawn, laneLeadingEdge: OverflowSlackCheck.laneLeadingEdge(capacity()))
        #expect(free == CGFloat(34))
        for _ in 0 ..< 10 {
            #expect(OverflowSlackCheck.lowered(held: 130, headroom: 0, freeRoom: free, unit: (180, 5), margin: margin) == nil)
        }
        // A frame left of the lane, such as a stale one over the notch, is not in the lane.
        let stale = OverflowSlackCheck.freeRoom(drawn: fieldDrawn + [CGRect(x: 800, y: 1, width: 22, height: 30)], laneLeadingEdge: 980.5)
        #expect(stale == CGFloat(34))
        #expect(OverflowSlackCheck.freeRoom(drawn: [], laneLeadingEdge: 980.5) == nil)
    }

    @Test("A unit comes back only when the room holds its width, a gap per item and the margin")
    func needsTheWholeUnit() {
        // 22 + 8 + 24 = 54.
        #expect(OverflowSlackCheck.lowered(held: 130, headroom: 0, freeRoom: 53, unit: (22, 1), margin: margin) == nil)
        #expect(OverflowSlackCheck.lowered(held: 130, headroom: 0, freeRoom: 54, unit: (22, 1), margin: margin) == CGFloat(130 - 22 - 24))
        #expect(OverflowSlackCheck.lowered(held: 30, headroom: 0, freeRoom: 300, unit: (22, 1), margin: margin) == 0)
        #expect(OverflowSlackCheck.lowered(held: nil, headroom: 0, freeRoom: 300, unit: (22, 1), margin: margin) == nil)
        #expect(OverflowSlackCheck.lowered(held: 130, headroom: 0, freeRoom: 300, unit: nil, margin: margin) == nil)
        #expect(OverflowSlackCheck.lowered(held: 130, headroom: 0, freeRoom: nil, unit: (22, 1), margin: margin) == nil)
    }

    @Test("With ample room the deficit drops enough that the concealed group comes back")
    func ampleRoomReturnsTheUnit() {
        let group = ["memory", "network", "cpu", "weather", "sensors"]
        let widths: [String: CGFloat] = ["memory": 24, "network": 24, "cpu": 64, "weather": 46, "sensors": 22, "thaw": 23, "a": 22, "b": 30]
        let lane = group + ["thaw", "a", "b"]
        let plan = { (budget: CGFloat) in
            LayoutSolver.planNotchOverflow(
                desiredFiltered: lane + ["H"], unmanagedUIDs: [], controlUIDs: ControlUIDs(visible: "thaw", hidden: "H", alwaysHidden: nil),
                sectionMap: [:], uidWidths: widths, availableWidth: budget, groups: MenuBarItemGroupPolicy.GroupSet(groups: [group])
            )
        }
        let arrowFree: CGFloat = 444
        #expect(plan(arrowFree - 262).overflowUIDs == group)
        let free = OverflowSlackCheck.freeRoom(drawn: [CGRect(x: 1280.5, y: 1, width: 23, height: 30)], laneLeadingEdge: 980.5)
        #expect(free == CGFloat(300))
        let lowered = OverflowSlackCheck.lowered(held: 262, headroom: 0, freeRoom: free, unit: (180, 5), margin: margin)
        #expect(lowered == CGFloat(262 - 180 - 24))
        #expect(plan(arrowFree - (lowered ?? 262)).overflowUIDs.isEmpty)
    }

    @Test("Headroom the budget already credits is not added again, so only the first concealed unit comes back")
    func creditedHeadroomReturnsOneUnit() {
        let widths: [String: CGFloat] = ["a": 40, "b": 40, "thaw": 0, "x": 200]
        let lane = ["a", "b", "thaw", "x"]
        let plan = { (budget: CGFloat) in
            LayoutSolver.planNotchOverflow(
                desiredFiltered: lane + ["H"], unmanagedUIDs: [], controlUIDs: ControlUIDs(visible: "thaw", hidden: "H", alwaysHidden: nil),
                sectionMap: [:], uidWidths: widths, availableWidth: budget, groups: .empty
            )
        }
        let concealed: Set = ["a", "b"]
        let arrowFree: CGFloat = 444
        let headroom = MenuBarItemManager.drawnHeadroom(arrowFree: arrowFree, widths: widths, concealed: [concealed])
        #expect(headroom == CGFloat(244))
        let held: CGFloat = 200
        let lowered = OverflowSlackCheck.lowered(held: held, headroom: headroom, freeRoom: 300, unit: (40, 1), margin: margin)
        #expect(lowered == CGFloat(244 - 40 - 24))
        #expect(plan(arrowFree - (lowered ?? held)).overflowUIDs == ["a"])
        // Lowered from the held deficit alone, the slack would count twice and both would come back.
        #expect(plan(arrowFree - (held - 40 - 24)).overflowUIDs.isEmpty)
        // Headroom the held deficit already covers changes nothing.
        #expect(OverflowSlackCheck.lowered(held: held, headroom: 0, freeRoom: 300, unit: (40, 1), margin: margin) == CGFloat(200 - 40 - 24))
        #expect(OverflowSlackCheck.lowered(held: 50, headroom: 200, freeRoom: 300, unit: (40, 1), margin: margin) == nil)
    }

    @Test("A settled pass lowers the held deficit once, only with the arrow down and room for the unit")
    func managerLowersOnMeasuredRoom() {
        let manager = MenuBarItemManager()
        let concealedItem = ItemsFixture.item("slack-a", bundle: "com.example.slack-a", x: 1000, width: 2, windowID: 9101)
        let drawnItem = ItemsFixture.item("slack-b", bundle: "com.example.slack-b", x: 1100, windowID: 9102)
        let concealed: Set<String> = [MenuBarItemTag.canonicalPersistentIdentifier(concealedItem.uniqueIdentifier)]
        let display = OverflowDeficits.Display(id: 1, width: 1728)
        let reading = { (up: Bool, free: CGFloat?) in
            OverflowStuckArrow.Reading(isUp: up, headroom: 0, display: 1, displayWidth: 1728, freeRoom: free)
        }
        manager.overflowDeficits.replaceParkedLane(width: 100, display: display)

        manager.ageParkedDeficit([concealedItem, drawnItem], arrow: reading(true, 300), concealed: concealed)
        #expect(manager.overflowDeficits.parkedLanes[1]?.width == CGFloat(100))
        manager.ageParkedDeficit([concealedItem, drawnItem], arrow: reading(false, 50), concealed: concealed)
        #expect(manager.overflowDeficits.parkedLanes[1]?.width == CGFloat(100))
        // The unit is charged a nominal 24: 24 + 8 + 24 = 56 fits in 60.
        manager.ageParkedDeficit([concealedItem, drawnItem], arrow: reading(false, 60), concealed: concealed)
        #expect(manager.overflowDeficits.parkedLanes[1]?.width == CGFloat(100 - 24 - 24))
    }

    @Test("A concealed app whose only item is absent from the inventory is a unit, and comes back with room")
    func concealedAbsenteeReturns() {
        let manager = MenuBarItemManager()
        manager.host.isNativeHidingActive = { true }
        let controller = RecordingSectionController()
        let drawn = ItemsFixture.item("slack-drawn-app", bundle: "com.example.slack-drawn-app", x: 1100, windowID: 9111)
        let absent = "com.example.slack-absent:slack-absent"
        let canonical = MenuBarItemTag.canonicalPersistentIdentifier(absent)
        controller.overflowHiddenIdentifiers = [canonical]
        _ = manager.withFoldedAbsentees(
            [drawn.uniqueIdentifier], recorded: [absent, drawn.uniqueIdentifier], items: [drawn], controller: controller,
            arrowUp: false, running: ["com.example.slack-absent", "com.example.slack-drawn-app"]
        )
        #expect(manager.overflowLaneUnits([drawn]) == [[canonical], [drawn.uniqueIdentifier]])
        manager.overflowDeficits.replaceParkedLane(width: 100, display: .init(id: 1, width: 1728))
        manager.ageParkedDeficit(
            [drawn], arrow: .init(isUp: false, headroom: 0, display: 1, displayWidth: 1728, freeRoom: 60), concealed: [canonical]
        )
        #expect(manager.overflowDeficits.parkedLanes[1]?.width == CGFloat(100 - 24 - 24))
    }

    @Test("The reading measures only drawn items, and nothing with the arrow up")
    func readingMeasuresDrawnItems() {
        let manager = MenuBarItemManager()
        let hidden = ItemsFixture.item("slack-hidden", bundle: "com.example.slack-hidden", x: 990, width: 40, windowID: 9201)
        let collapsed = ItemsFixture.item("slack-collapsed", bundle: "com.example.slack-collapsed", x: 985, width: 2, windowID: 9202)
        let drawn = ItemsFixture.item("slack-drawn", bundle: "com.example.slack-drawn", x: 1060.5, width: 30, windowID: 9203)
        let concealed: Set<String> = [MenuBarItemTag.canonicalPersistentIdentifier(hidden.uniqueIdentifier)]
        let down = manager.overflowArrowReading(
            isUp: false, arrowFree: 400, widths: [:], items: [hidden, collapsed, drawn], capacity: capacity(), concealed: [concealed, []]
        )
        #expect(down.freeRoom == CGFloat(80))
        #expect(down.headroom == CGFloat(400))
        // Room a pill that just left still holds in the budget is not free.
        let held = manager.overflowArrowReading(
            isUp: false, arrowFree: 400, widths: [:], items: [hidden, collapsed, drawn], capacity: capacity(), concealed: [concealed, []], pillShortfall: 30
        )
        #expect(held.freeRoom == CGFloat(50))
        let gone = manager.overflowArrowReading(
            isUp: false, arrowFree: 400, widths: [:], items: [hidden, collapsed, drawn], capacity: capacity(), concealed: [concealed, []], pillShortfall: 90
        )
        #expect(gone.freeRoom == CGFloat(0))
        let up = manager.overflowArrowReading(
            isUp: true, arrowFree: 400, widths: [:], items: [hidden, collapsed, drawn], capacity: capacity(), concealed: [concealed, []]
        )
        #expect(up.freeRoom == nil)
    }
}
