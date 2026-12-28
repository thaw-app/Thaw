//
//  ControlOrderRulesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Control order rules write the dividers between their sections")
struct ControlOrderRulesStructureTests {
    private static func item(_ tag: MenuBarItemTag, x: CGFloat, width: CGFloat = 22, windowID: CGWindowID) -> MenuBarItem {
        ItemsFixture.item(tag.title, tag: tag, x: x, width: width, windowID: windowID, ownerPID: 999_973, sourcePID: 999_973)
    }

    private static func app(_ title: String, x: CGFloat, windowID: CGWindowID) -> MenuBarItem {
        item(MenuBarItemTag(namespace: .string("com.example.order"), title: title, instanceIndex: 0), x: x, windowID: windowID)
    }

    @Test("The structural order runs Always Hidden, its divider, Hidden, its divider, then Visible")
    func structuralOrderWithBothDividers() {
        let always = Self.app("Always", x: 0, windowID: 1)
        let alwaysDivider = Self.item(.alwaysHiddenControlItem, x: 30, width: 1, windowID: 2)
        let hidden = Self.app("Hidden", x: 40, windowID: 3)
        let hiddenDivider = Self.item(.hiddenControlItem, x: 70, width: 1, windowID: 4)
        let visible = Self.app("Visible", x: 80, windowID: 5)

        let order = ControlOrderRules.structuralOrder(
            alwaysHiddenItems: [always],
            alwaysHiddenControlItem: alwaysDivider,
            hiddenItems: [hidden],
            hiddenControlItem: hiddenDivider,
            visibleSegment: [visible]
        )

        #expect(order.map(\.windowID) == [1, 2, 3, 4, 5])
    }

    @Test("The Always Hidden divider is optional in the structural order")
    func structuralOrderWithoutAlwaysHiddenDivider() {
        let hiddenDivider = Self.item(.hiddenControlItem, x: 70, width: 1, windowID: 4)
        let order = ControlOrderRules.structuralOrder(
            alwaysHiddenItems: [],
            alwaysHiddenControlItem: nil,
            hiddenItems: [],
            hiddenControlItem: hiddenDivider,
            visibleSegment: []
        )
        #expect(order.map(\.windowID) == [4])
    }

    @Test("Without a visible control nothing is stranded")
    func noVisibleControlIsNotStranded() {
        #expect(!ControlOrderRules.visibleControlIsStranded(among: [Self.app("A", x: 100, windowID: 1)]))
    }

    @Test("A visible control parked at the sentinel x is stranded")
    func sentinelVisibleControlIsStranded() {
        let display = CGDisplayBounds(CGMainDisplayID())
        let parked = MenuBarItem(
            tag: .visibleControlItem,
            windowID: 9,
            ownerPID: 999_973,
            sourcePID: 999_973,
            bounds: CGRect(x: -1, y: display.maxY + 500, width: 22, height: 24),
            title: nil,
            isOnScreen: true
        )
        #expect(ControlOrderRules.visibleControlIsStranded(among: [parked]))
    }

    @Test("Manual re-lays the controls when Thaw's icon is drawn left of the Hidden divider, and only then")
    func manualRelaysInvertedControls() {
        // Positions follow the main display, so the test does not depend on how wide the machine's screen is.
        let dividerX = CGDisplayBounds(CGMainDisplayID()).midX
        let icon = Self.item(.visibleControlItem, x: dividerX - 307, width: 35, windowID: 1)
        let divider = Self.item(.hiddenControlItem, x: dividerX, width: 3, windowID: 2)
        let pair = ControlItemPair(hidden: divider, alwaysHidden: nil)
        #expect(ControlOrderRules.manualRelaysControls(pair, among: [icon, divider]))

        let inOrder = Self.item(.visibleControlItem, x: dividerX + 52, width: 35, windowID: 1)
        #expect(!ControlOrderRules.manualRelaysControls(pair, among: [inOrder, divider]))
        #expect(!ControlOrderRules.manualRelaysControls(nil, among: [icon]), "without a known divider there is no order to judge")
    }

    @Test("A non-anchored item right of an anchored system item is a violation")
    func nonAnchoredAfterAnchored() {
        let clock = Self.item(.clock, x: 100, windowID: 1)
        let app = Self.app("App", x: 200, windowID: 2)
        let display = CGRect(x: 0, y: 0, width: 2000, height: 1000)

        let violation = ControlOrderRules.anchoredTrailingViolation(in: [clock, app], displays: [display])

        #expect(violation?.contains("sits right of the anchored trailing group") == true)
        #expect(ControlOrderRules.anchoredTrailingViolation(in: [app, clock], displays: [display]) == nil)
    }

    /// The rules judge parked frames against the displays the caller listed once for the pass.
    @Test("An app right of the anchored group is found on a listed display away from the origin")
    func anchoredViolationOnListedDisplay() {
        let display = CGRect(x: 40000, y: 0, width: 1920, height: 1080)
        let items = [
            Self.item(MenuBarItemTag(namespace: .menuBarAgent, title: "ControlCenter"), x: 40160, windowID: 1),
            Self.item(MenuBarItemTag(namespace: .menuBarAgent, title: "Clock"), x: 40190, windowID: 2),
            Self.app("App", x: 40300, windowID: 3),
        ]
        #expect(ControlOrderRules.anchoredTrailingViolation(in: items, displays: [display]) != nil)
    }
}

@MainActor
@Suite("The freshest recorded visible order")
struct RecordedVisibleOrderTests {
    @Test("A native rearrangement takes precedence over the controller's launch order")
    func mirroredOrderWins() {
        let launchOrder = ["A", "B", "Thaw"]
        let draggedOrder = ["Thaw", "B", "A"]
        #expect(
            ControlOrderRules.freshestRecordedVisibleOrder(
                mirroredOrder: draggedOrder,
                controllerOrder: launchOrder
            ) == draggedOrder
        )
    }

    @Test("The controller supplies the order before the first cache snapshot")
    func controllerOrderIsFallback() {
        #expect(
            ControlOrderRules.freshestRecordedVisibleOrder(
                mirroredOrder: nil,
                controllerOrder: ["A", "Thaw"]
            ) == ["A", "Thaw"]
        )
        #expect(
            ControlOrderRules.freshestRecordedVisibleOrder(
                mirroredOrder: nil,
                controllerOrder: nil
            ).isEmpty
        )
    }

    @Test("An explicitly empty mirror does not revive stale entries")
    func emptyMirrorWins() {
        #expect(
            ControlOrderRules.freshestRecordedVisibleOrder(
                mirroredOrder: [],
                controllerOrder: ["A", "Thaw"]
            ).isEmpty
        )
    }

    @Test("A drag newer than the mirror leaves the order to the bar")
    func dragNewerThanTheMirrorLeavesTheOrderToTheBar() {
        #expect(
            ControlOrderRules.freshestRecordedVisibleOrder(
                mirroredOrder: ["A", "Thaw"],
                controllerOrder: ["Thaw", "A"],
                userDraggedSinceMirror: true
            ).isEmpty
        )
        #expect(
            ControlOrderRules.freshestRecordedVisibleOrder(
                mirroredOrder: ["A", "Thaw"],
                controllerOrder: ["Thaw", "A"],
                userDraggedSinceMirror: false
            ) == ["A", "Thaw"]
        )
    }

    @Test("The structural pass after a drag keeps the drop")
    func structuralPassAfterADragKeepsTheDrop() {
        func app(_ name: String, x: CGFloat) -> MenuBarItem {
            item(MenuBarItemTag(namespace: .string("com.example.\(name)"), title: "Item"), x: x)
        }
        let apps = zip(
            ["droppy", "cyberark", "floe", "crashplan", "okta", "cortex", "netskope", "jamf", "shottr"],
            [1152, 1190, 1230, 1260, 1292, 1332, 1370, 1446, 1565] as [CGFloat]
        ).map { app($0, x: $1) }
        let thaw = item(.visibleControlItem, x: 1595)
        let controlCenter = item(MenuBarItemTag(namespace: .menuBarAgent, title: "ControlCenter"), x: 1637)
        let clock = item(MenuBarItemTag(namespace: .menuBarAgent, title: "Clock"), x: 1676)
        let launchOrder = (apps.prefix(2) + [thaw] + apps.dropFirst(2) + [controlCenter, clock]).map(\.uniqueIdentifier)
        let barOrder = (apps + [thaw, controlCenter, clock]).map(\.uniqueIdentifier)

        func segment(draggedSinceMirror: Bool) -> [String] {
            let saved = ControlOrderRules.freshestRecordedVisibleOrder(
                mirroredOrder: launchOrder,
                controllerOrder: nil,
                userDraggedSinceMirror: draggedSinceMirror
            )
            return ControlOrderRules.structuralVisibleSegment(
                ordinaryVisibleItems: apps + [controlCenter, clock],
                visibleControl: thaw,
                savedOrder: saved
            ).map(\.uniqueIdentifier)
        }

        #expect(segment(draggedSinceMirror: true) == barOrder)
        #expect(segment(draggedSinceMirror: false) == launchOrder)
    }

    private func item(_ tag: MenuBarItemTag, x: CGFloat) -> MenuBarItem {
        ItemsFixture.item(tag.title, tag: tag, x: x, y: 3, width: 20, ownerPID: 1, sourcePID: 1)
    }
}

@MainActor
@Suite("Section order geometry refusal")
struct SectionOrderGeometryRefusalTests {
    private static let display = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private static let secondaryDisplay = CGRect(x: 1512, y: 0, width: 1920, height: 1080)

    private static func makeItem(
        _ tag: MenuBarItemTag,
        x: CGFloat,
        y: CGFloat = 4,
        width: CGFloat = 24,
        windowID: CGWindowID
    ) -> MenuBarItem {
        ItemsFixture.item(tag.title, tag: tag, x: x, y: y, width: width, windowID: windowID, ownerPID: 999_974, sourcePID: 999_974)
    }

    private static func makeApp(_ name: String, x: CGFloat, windowID: CGWindowID) -> MenuBarItem {
        makeItem(MenuBarItemTag(namespace: .string("com.example.\(name)"), title: "Item-0", instanceIndex: 0), x: x, windowID: windowID)
    }

    @Test("Reversed Hidden and Visible controls refuse visible section writes")
    func reversedControlsRefuseVisibleSection() {
        let visibleControl = Self.makeItem(.visibleControlItem, x: 1130, width: 31, windowID: 1)
        let appOne = Self.makeApp("alpha", x: 1168, windowID: 2)
        let hiddenDivider = Self.makeItem(.hiddenControlItem, x: 1402, width: 3, windowID: 3)
        let controlCenter = Self.makeItem(MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.controlcenter"), x: 1413, width: 26, windowID: 4)
        let clock = Self.makeItem(MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.clock"), x: 1455, width: 37, windowID: 5)
        let pair = ControlItemPair(hidden: hiddenDivider, alwaysHidden: nil)
        let items = [visibleControl, appOne, hiddenDivider, controlCenter, clock]

        let refusal = ControlOrderRules.sectionOrderGeometryRefusal(
            section: .visible,
            controlItems: pair,
            items: items,
            displays: [Self.display]
        )
        #expect(refusal == "the Hidden divider reads right of Thaw's icon")
        #expect(ControlOrderRules.sectionOrderGeometryRefusal(
            section: .hidden,
            controlItems: pair,
            items: items,
            displays: [Self.display]
        ) == nil)
        #expect(ControlOrderRules.sectionOrderGeometryRefusal(
            section: .alwaysHidden,
            controlItems: pair,
            items: items,
            displays: [Self.display]
        ) == nil)
    }

    @Test("A parked Hidden divider or one right of the Clock refuses visible section writes")
    func misplacedHiddenDividerRefusesVisibleSection() {
        let visibleControl = Self.makeItem(.visibleControlItem, x: 1295, width: 31, windowID: 1)
        let appOne = Self.makeApp("alpha", x: 1120, windowID: 2)
        let clock = Self.makeItem(MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.clock"), x: 1455, width: 37, windowID: 3)

        let parkedHidden = Self.makeItem(.hiddenControlItem, x: -1, y: 986, width: 3, windowID: 4)
        let parkedPair = ControlItemPair(hidden: parkedHidden, alwaysHidden: nil)
        #expect(ControlOrderRules.sectionOrderGeometryRefusal(
            section: .visible,
            controlItems: parkedPair,
            items: [parkedHidden, appOne, visibleControl, clock],
            displays: [Self.display]
        ) != nil)

        let trailingHidden = Self.makeItem(.hiddenControlItem, x: 1495, width: 3, windowID: 5)
        let trailingPair = ControlItemPair(hidden: trailingHidden, alwaysHidden: nil)
        #expect(ControlOrderRules.sectionOrderGeometryRefusal(
            section: .visible,
            controlItems: trailingPair,
            items: [appOne, visibleControl, clock, trailingHidden],
            displays: [Self.display]
        ) != nil)
    }

    @Test("Absent dividers or a disabled Thaw icon still allow visible section writes")
    func absentControlsRemainAllowed() {
        let appOne = Self.makeApp("alpha", x: 1200, windowID: 1)
        let hiddenDivider = Self.makeItem(.hiddenControlItem, x: 1100, width: 3, windowID: 2)
        let clock = Self.makeItem(MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.clock"), x: 1455, width: 37, windowID: 3)

        #expect(ControlOrderRules.sectionOrderGeometryRefusal(
            section: .visible,
            controlItems: nil,
            items: [appOne, clock],
            displays: [Self.display]
        ) == nil)
        #expect(ControlOrderRules.sectionOrderGeometryRefusal(
            section: .visible,
            controlItems: ControlItemPair(hidden: hiddenDivider, alwaysHidden: nil),
            items: [hiddenDivider, appOne, clock],
            displays: [Self.display]
        ) == nil)
    }

    @Test("Frames spanning multiple displays refuse writes for every section")
    func mixedDisplayFramesRefuseEverySection() {
        let hiddenDivider = Self.makeItem(.hiddenControlItem, x: 1050, width: 3, windowID: 1)
        let visibleControl = Self.makeItem(.visibleControlItem, x: 1295, width: 31, windowID: 2)
        let secondBarApp = Self.makeApp("secondbar", x: 1800, windowID: 3)
        let pair = ControlItemPair(hidden: hiddenDivider, alwaysHidden: nil)
        let items = [hiddenDivider, visibleControl, secondBarApp]
        let displays = [Self.display, Self.secondaryDisplay]

        #expect(ControlOrderRules.sectionOrderGeometryRefusal(section: .visible, controlItems: pair, items: items, displays: displays) != nil)
        #expect(ControlOrderRules.sectionOrderGeometryRefusal(section: .hidden, controlItems: pair, items: items, displays: displays) != nil)
        #expect(ControlOrderRules.sectionOrderGeometryRefusal(section: .alwaysHidden, controlItems: pair, items: items, displays: displays) != nil)
    }

    @Test("Canonical single-display geometry permits visible section writes")
    func canonicalGeometryPermitsVisibleWrite() {
        let alwaysHiddenDivider = Self.makeItem(.alwaysHiddenControlItem, x: 1049, width: 3, windowID: 1)
        let hiddenDivider = Self.makeItem(.hiddenControlItem, x: 1050, width: 3, windowID: 2)
        let appOne = Self.makeApp("alpha", x: 1120, windowID: 3)
        let visibleControl = Self.makeItem(.visibleControlItem, x: 1295, width: 31, windowID: 4)
        let controlCenter = Self.makeItem(MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.controlcenter"), x: 1413, width: 26, windowID: 5)
        let clock = Self.makeItem(MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.clock"), x: 1455, width: 37, windowID: 6)
        let pair = ControlItemPair(hidden: hiddenDivider, alwaysHidden: alwaysHiddenDivider)
        let items = [alwaysHiddenDivider, hiddenDivider, appOne, visibleControl, controlCenter, clock]

        #expect(ControlOrderRules.sectionOrderGeometryRefusal(
            section: .visible,
            controlItems: pair,
            items: items,
            displays: [Self.display]
        ) == nil)
    }

    @Test("A refused geometry stops the fallback write and reads as blocked to the move loop")
    func refusalStopsWriteAndReadsAsBlocked() {
        let manager = MenuBarItemManager()
        let items = [
            Self.makeItem(.visibleControlItem, x: 1130, width: 31, windowID: 1),
            Self.makeApp("alpha", x: 1168, windowID: 2),
            Self.makeItem(.hiddenControlItem, x: 1402, width: 3, windowID: 3),
        ]
        #expect(manager.sectionOrderGeometryBlocked(section: .visible, liveItems: items, context: "test", displays: [Self.display]))
        #expect(!manager.shouldApplySectionOrderFallback(
            section: .visible, desiredOrder: [], liveItems: items, reason: .userReorder, displays: [Self.display]
        ))
        #expect(!manager.sectionOrderGeometryBlocked(section: .hidden, liveItems: items, context: "test", displays: [Self.display]))
    }
}

@Suite("Authored order budget")
struct AuthoredOrderBudgetTests {
    @Test("Refused passes don't use up the attempts of a Visible edit")
    func refusalsAreWaits() {
        var budget = AuthoredOrderBudget(maximumFailures: 3)
        for _ in 0 ..< 5 {
            #expect(budget.pauseAfterPass(isRefused: true) == AuthoredOrderBudget.refusalPause)
        }
        #expect(budget.pauseAfterPass(isRefused: false) == AuthoredOrderBudget.failurePause)
        #expect(budget.pauseAfterPass(isRefused: false) == AuthoredOrderBudget.failurePause)
        #expect(budget.pauseAfterPass(isRefused: false) == nil)
        #expect(budget.passes == 8)
    }

    @Test("A refusal that never ends gives the edit up")
    func endlessRefusalGivesUp() {
        var budget = AuthoredOrderBudget(maximumFailures: 3)
        var pauses = 0
        while budget.pauseAfterPass(isRefused: true) != nil, pauses < 100 {
            pauses += 1
        }
        #expect(pauses == AuthoredOrderBudget.maximumRefusals - 1)
    }
}
