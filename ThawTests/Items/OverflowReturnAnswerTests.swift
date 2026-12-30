//
//  OverflowReturnAnswerTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawLayout

@MainActor
@Suite("A return the arrow answers is not made again on the same room")
struct OverflowReturnAnswerTests {
    private let screen = CGRect(x: 0, y: 0, width: 1728, height: 1117)
    private let display = OverflowDeficits.Display(id: 1, width: 1728)
    private let concealed = ItemsFixture.item("answer-a", bundle: "com.example.answer-a", x: 1000, width: 2, windowID: 9301)
    private let returned = ItemsFixture.item("answer-a", bundle: "com.example.answer-a", x: 1000, width: 24, windowID: 9301)
    private let drawn = ItemsFixture.item("answer-b", bundle: "com.example.answer-b", x: 1100, windowID: 9302)

    private var uid: String {
        MenuBarItemTag.canonicalPersistentIdentifier(concealed.uniqueIdentifier)
    }

    private func reading(up: Bool, free: CGFloat? = nil, edge: CGFloat? = nil) -> OverflowStuckArrow.Reading {
        .init(isUp: up, headroom: 0, display: 1, displayWidth: 1728, freeRoom: free, laneLeadingEdge: edge)
    }

    /// A manager with 100 points held back, and the item concealed.
    private func setUp() -> (MenuBarItemManager, RecordingSectionController) {
        let manager = MenuBarItemManager()
        let controller = RecordingSectionController()
        controller.overflowHiddenIdentifiers = [uid]
        // The memo compares against what overflow conceals now.
        manager.host.sectionController = { controller }
        manager.overflowDeficits.replaceParkedLane(width: 100, display: display)
        return (manager, controller)
    }

    /// What a settled pass learns from the arrow before it plans.
    private func pass(_ manager: MenuBarItemManager, _ items: [MenuBarItem], _ arrow: OverflowStuckArrow.Reading, concealed: Set<String> = []) {
        manager.returnAnsweredByArrow(items, arrow: arrow)
        manager.ageParkedDeficit(items, arrow: arrow, concealed: concealed)
    }

    /// Hands the item back and has the arrow answer it.
    private func returnAndAnswer(_ manager: MenuBarItemManager, _ controller: RecordingSectionController) {
        manager.noteOverflowReturns(planned: [], controller: controller)
        controller.overflowHiddenIdentifiers = []
        pass(manager, [returned, drawn], reading(up: true))
    }

    @Test("A failed wide return does not block one narrower unit, but they cannot all spend the same room")
    func failedReturnReservesMeasuredSlackOnce() {
        let failure = OverflowFailedReturn(display: 1, displayWidth: 1728, freeRoom: 100, returnedWidth: 100)
        let units = [["wide"], ["small1"], ["small2"]]
        let width: (String) -> CGFloat = { $0 == "wide" ? 100 : 35 }
        let held = MenuBarItemManager.heldNativeReturnUnits(
            units, reading: reading(up: false, free: 100), failed: failure, concealedWidth: 0, width: width
        )
        #expect(held == ["wide", "small1"])
        #expect(MenuBarItemManager.heldNativeReturnUnits(
            units, reading: nil, failed: failure, concealedWidth: 0, width: width
        ) == ["wide", "small1", "small2"])
        #expect(MenuBarItemManager.heldNativeReturnUnits(
            units, reading: reading(up: true), failed: failure, concealedWidth: 0, width: width
        ) == ["wide", "small1", "small2"])
    }

    @Test("A held return is reserved before replanning so an unrelated seated item stays visible")
    func reservesHeldReturnBeforeSolving() {
        let seated = "com.example.seated:Item"
        let failed = "com.example.failed:Item"
        let visible = "visible-control"
        let controls = ControlUIDs(visible: visible, hidden: "hidden-control", alwaysHidden: nil)
        let order = [visible, seated, failed, controls.hidden]
        let sections = [visible: MenuBarSection.Name.visible.rawValue, seated: MenuBarSection.Name.visible.rawValue,
                        failed: MenuBarSection.Name.visible.rawValue, controls.hidden: MenuBarSection.Name.hidden.rawValue]
        let widths: [String: CGFloat] = [visible: 1, seated: 60, failed: 60]
        let capacity = MenuBarCapacitySnapshot(
            displayID: display.id,
            displayBounds: screen,
            notchFrame: nil,
            applicationMenuFrame: nil,
            trailingBoundary: screen.maxX,
            overflowControlBounds: []
        )
        let context = MenuBarItemManager.OverflowPlanContext(
            display: display,
            capacity: capacity,
            referenceBudget: 100,
            availableWidth: 100,
            geometricAvailableWidth: 100,
            overflowControlBounds: [],
            isNativeOverflowActive: false,
            usesCacheInventory: true,
            items: [],
            visibleLive: [],
            visibleControlWidth: 1,
            desiredFiltered: order,
            unmanagedUIDs: [],
            controlUIDs: controls,
            sectionMap: sections,
            uidWidths: widths,
            trailingLaneItemWidth: 121,
            collapsedWidthCount: 0
        )
        let groups = MenuBarItemGroupPolicy.GroupSet(groups: [])
        let raw = LayoutSolver.planNotchOverflow(
            desiredFiltered: order,
            unmanagedUIDs: [],
            controlUIDs: controls,
            sectionMap: sections,
            uidWidths: widths,
            availableWidth: 100,
            groups: groups
        )
        #expect(raw.overflowUIDs == [seated])
        let replanned = MenuBarItemManager.reservingConcealedFailedItems(
            in: raw,
            context: context,
            using: .init(
                budget: 100,
                seatedCanonicalUIDs: [seated],
                concealedFailedCanonicalUIDs: [],
                groups: groups,
                heldReturns: [failed]
            )
        )
        #expect(replanned.overflowUIDs == [failed])
    }

    @Test("The memo applies only on its display, to every unit, short of a gap more room")
    func failedReturnScope() {
        let failed = OverflowFailedReturn(display: 1, displayWidth: 1728, freeRoom: 60)
        let now = reading(up: false, free: 67)
        #expect(failed.matches(now))
        #expect(!failed.matches(.init(isUp: false, headroom: 0, display: 1, displayWidth: 1512, freeRoom: 67)))
        #expect(!failed.matches(.init(isUp: false, headroom: 0, display: 2, displayWidth: 1728, freeRoom: 67)))
        #expect(failed.blocks(reading: now, concealedWidth: 0))
        #expect(!failed.blocks(reading: reading(up: false, free: 68), concealedWidth: 0))
        let unmeasured = OverflowFailedReturn(display: 1, displayWidth: 1728, freeRoom: nil)
        #expect(!unmeasured.blocks(reading: now, concealedWidth: 0))
    }

    @Test("Concealing more after a failed return does not read as room, so nothing is handed back")
    func concealingMoreIsNotRoom() {
        // The field cycle: the return was made with 128 points free and 120 concealed. The arrow came
        // back, overflow concealed more (173 points), and the lane read 177 points free.
        let failed = OverflowFailedReturn(display: 1, displayWidth: 1728, freeRoom: 128, concealedWidth: 120)
        #expect(failed.blocks(reading: reading(up: false, free: 177), concealedWidth: 173))
        // 14:20: the memo had 174 free, then the lane read 223 with 53 points more concealed.
        let later = OverflowFailedReturn(display: 1, displayWidth: 1728, freeRoom: 174, concealedWidth: 120)
        #expect(later.blocks(reading: reading(up: false, free: 223), concealedWidth: 173))
        // A 64.5 point Live Activity ending frees that much real room, and returns resume.
        #expect(!failed.blocks(reading: reading(up: false, free: 241.5), concealedWidth: 173))
    }

    @Test("Lowered on measured room, the unit returns; the arrow answering it is remembered and adds nothing to the deficit")
    func answeredReturnIsRemembered() {
        let (manager, controller) = setUp()
        pass(manager, [concealed, drawn], reading(up: false, free: 120), concealed: [uid])
        #expect(manager.overflowDeficits.parkedLanes[1]?.width == CGFloat(52))

        returnAndAnswer(manager, controller)
        #expect(manager.returnStore.failedReturn?.returnedWidth == OverflowDeficits.nominalStatusItemWidth)
        #expect(manager.returnStore.pendingReturn == nil)
        #expect(manager.overflowDeficits.parkedLanes[1]?.width == CGFloat(52))
    }

    @Test("A bar with no room for the unit lowers nothing and hands nothing back, pass after pass")
    func fullBarHandsNothingBack() {
        let (manager, _) = setUp()
        for _ in 0 ..< 5 {
            pass(manager, [concealed, drawn], reading(up: false, free: 34), concealed: [uid])
        }
        #expect(manager.overflowDeficits.parkedLanes[1]?.width == CGFloat(100))
        #expect(manager.returnStore.failedReturn == nil)
    }

    /// A wrong free-room reading lowered the deficit on every arrow-down pass, and the arrow answered each time.
    @Test("A return the arrow answered is not retried on the same free room, only once the room grows by a gap")
    func failedReturnIsNotRetried() {
        let (manager, controller) = setUp()
        // 60 free holds the 24-point unit, its gap and the margin.
        pass(manager, [concealed, drawn], reading(up: false, free: 60), concealed: [uid])
        returnAndAnswer(manager, controller)

        controller.overflowHiddenIdentifiers = [uid]
        for _ in 0 ..< 3 {
            pass(manager, [concealed, drawn], reading(up: false, free: 60), concealed: [uid])
        }
        #expect(manager.overflowDeficits.parkedLanes[1]?.width == CGFloat(52))

        // A gap more room than the return had is new evidence, so the unit is tried again.
        pass(manager, [concealed, drawn], reading(up: false, free: 60 + OverflowSlackCheck.gapPerItem), concealed: [uid])
        #expect(manager.overflowDeficits.parkedLanes[1]?.width == CGFloat(4))
    }

    @Test("An arrow with a cause of its own does not answer a return")
    func arrowWithItsOwnCause() {
        let made = OverflowFailedReturn(
            display: 1, displayWidth: 1728, freeRoom: 60, pills: ["pill-a"], apps: ["com.example.one", "com.example.two"], laneLeadingEdge: 980
        )
        #expect(made.isAnswered(by: reading(up: true, edge: 980.5), apps: ["com.example.one"], pills: ["pill-a"]))
        #expect(!made.isAnswered(by: reading(up: true, edge: 1100), apps: ["com.example.one"], pills: []), "longer app menus")
        #expect(!made.isAnswered(by: reading(up: true, edge: 980), apps: ["com.example.three"], pills: []), "an app that launched")
        #expect(!made.isAnswered(by: reading(up: true, edge: 980), apps: [], pills: ["pill-b"]), "a pill that arrived")
        #expect(made.isAnswered(by: reading(up: true), apps: [], pills: []), "an unknown edge says nothing")
    }

    @Test("A pill that arrives with the arrow keeps the answer from holding returns; the same pills do not")
    func pillArrivalIsNotAMemo() {
        let pillA = "com.apple.MenuBarAgent:live-activity-pill-a"
        let pillB = "com.apple.MenuBarAgent:live-activity-pill-b"
        func isHeld(pillsAtReturn: [String], pillsAtAnswer: [String]) -> Bool {
            let (manager, controller) = setUp()
            manager.noteOverflowPills(pillsAtReturn)
            pass(manager, [concealed, drawn], reading(up: false, free: 120), concealed: [uid])
            manager.noteOverflowReturns(planned: [], controller: controller)
            manager.noteOverflowPills(pillsAtAnswer)
            pass(manager, [returned, drawn], reading(up: true))
            return manager.returnStore.failedReturn != nil
        }
        #expect(!isHeld(pillsAtReturn: [pillA], pillsAtAnswer: [pillA, pillB]))
        #expect(isHeld(pillsAtReturn: [pillA], pillsAtAnswer: [pillA + ":1"]))
    }
}
