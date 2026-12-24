//
//  NativeMirrorOrderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// iStat Menus' readouts, one automatic group, authored cpu first while the bar keeps them in another order.
@MainActor
@Suite("Under Native hiding the bar's order never replaces the authored one", .scratchDefaults)
struct NativeMirrorOrderTests {
    private static let displays = [CGRect(x: 0, y: 0, width: 1728, height: 1117)]
    private static let istat = "com.bjango.istatmenus.status"

    private static func readout(_ name: String, x: CGFloat, windowID: CGWindowID) -> MenuBarItem {
        let title = "com.bjango.istatmenus.\(name)"
        return ItemsFixture.item(
            title, tag: MenuBarItemTag(namespace: .string(istat), title: title),
            x: x, y: 4.5, width: 30, windowID: windowID, ownerPID: 500, sourcePID: 500
        )
    }

    private static let cpu = readout("cpu", x: 1300, windowID: 3)
    private static let memory = readout("memory", x: 1240, windowID: 1)
    private static let network = readout("network", x: 1270, windowID: 2)
    private static let authored = [cpu, memory, network].map(\.uniqueIdentifier)

    /// The saved Visible order after the apply attempts gave up and the mirror ran on the physical bar.
    private static func savedAfterReleasedApply(native: Bool) -> [String]? {
        let key = MenuBarSectionName.visible.rawValue
        let manager = MenuBarItemManager()
        manager.host.isNativeHidingActive = { native }
        manager.savedSectionOrder = [key: authored]
        var cache = MenuBarItemCache(displayID: nil)
        // The bar shows memory, network, cpu.
        cache[.visible] = MenuBarItem.sortByLeadingEdge([cpu, memory, network])

        // Three applies fail while the authored order is pending; the mirror keeps it.
        manager.authoredVisibleOrderPendingPhysicalApply = true
        manager.mirrorSavedSectionOrderIfSettled(from: cache, displays: displays)
        // releaseUnrealizedAuthoredVisibleOrder gives the apply up, and the next mirror runs.
        manager.authoredVisibleOrderPendingPhysicalApply = false
        manager.mirrorSavedSectionOrderIfSettled(from: cache, displays: displays)
        return manager.savedSectionOrder[key]
    }

    @Test("Under Native hiding cpu stays first after the apply is released")
    func nativeKeepsAuthoredOrder() {
        #expect(Self.savedAfterReleasedApply(native: true) == Self.authored)
    }

    @Test("Under Standard hiding the bar still wins, as before")
    func standardFollowsTheBar() {
        #expect(Self.savedAfterReleasedApply(native: false) == [Self.memory, Self.network, Self.cpu].map(\.uniqueIdentifier))
    }

    /// The saved Visible order after the user ⌘-drags memory ahead of cpu on the bar.
    private static func savedAfterUserDrag(placedByUser: Bool, dragEnded: Bool) -> [String]? {
        let key = MenuBarSectionName.visible.rawValue
        let manager = MenuBarItemManager()
        manager.host.isNativeHidingActive = { true }
        manager.savedSectionOrder = [key: [cpu, memory, network].map(\.uniqueIdentifier)]
        if dragEnded {
            manager.lastUserMenuBarDragEnd = .now
        }
        var cache = MenuBarItemCache(displayID: nil)
        cache[.visible] = [
            readout("memory", x: 1240, windowID: 1),
            readout("cpu", x: 1270, windowID: 3),
            readout("network", x: 1300, windowID: 2),
        ]
        manager.mirrorSavedSectionOrderIfSettled(from: cache, placedByUser: placedByUser, displays: displays)
        return manager.savedSectionOrder[key]
    }

    @Test("Under Native hiding a ⌘-drag on the bar reorders known items")
    func userDragReorders() {
        let dragged = [Self.memory, Self.cpu, Self.network].map(\.uniqueIdentifier)
        #expect(Self.savedAfterUserDrag(placedByUser: true, dragEnded: true) == dragged)
        // The structural pass mirrors with placedByUser; a mirror the drag's end reaches first counts the same.
        #expect(Self.savedAfterUserDrag(placedByUser: false, dragEnded: true) == dragged)
    }

    /// The bar after macOS reseated iStat Menus' readouts, long after a drag put memory first.
    private static var reseated: MenuBarItemCache {
        var cache = MenuBarItemCache(displayID: nil)
        cache[.visible] = [
            readout("network", x: 1240, windowID: 2),
            readout("memory", x: 1270, windowID: 1),
            readout("cpu", x: 1300, windowID: 3),
        ]
        return cache
    }

    /// A manager on a test clock whose saved Visible order is cpu, memory, network and whose
    /// user dragged at start, with a wake holding the mirror 2 s later.
    private static func managerAfterDrag(clock: TestClock, start: ContinuousClock.Instant) -> MenuBarItemManager {
        clock.now = start
        let manager = MenuBarItemManager(barSettling: BarSettling(now: { clock.now }))
        manager.host.isNativeHidingActive = { true }
        manager.savedSectionOrder = [MenuBarSectionName.visible.rawValue: authored]
        manager.lastUserMenuBarDragEnd = start
        return manager
    }

    @Test("A Command-drag's order is recorded at the drag and holds when macOS reseats the group later")
    func dragOrderHoldsAgainstLaterReseat() {
        let key = MenuBarSectionName.visible.rawValue
        let clock = TestClock()
        let start = ContinuousClock.now
        let manager = Self.managerAfterDrag(clock: clock, start: start)
        let dragged = [Self.memory, Self.cpu, Self.network]
        var cache = MenuBarItemCache(displayID: nil)
        cache[.visible] = [
            Self.readout("memory", x: 1240, windowID: 1),
            Self.readout("cpu", x: 1270, windowID: 3),
            Self.readout("network", x: 1300, windowID: 2),
        ]
        manager.itemCache = cache
        // The settle after the drag ends: the adoption records the bar's order as the user's.
        clock.now = start + .milliseconds(1500)
        manager.recordUserDragOrder(displays: Self.displays)
        #expect(manager.savedSectionOrder[key] == dragged.map(\.uniqueIdentifier))

        clock.now = start + .seconds(2)
        manager.barSettling.note(.screensWoke)
        manager.mirrorSavedSectionOrderIfSettled(from: Self.reseated, displays: Self.displays)
        #expect(manager.savedSectionOrder[key] == dragged.map(\.uniqueIdentifier), "held by the wake")

        clock.now = start + .seconds(40)
        manager.mirrorSavedSectionOrderIfSettled(from: Self.reseated, displays: Self.displays)
        #expect(manager.savedSectionOrder[key] == dragged.map(\.uniqueIdentifier))
    }

    @Test("A drag the gate held out of every mirror stops counting once its window closes")
    func unrecordedDragExpires() {
        let key = MenuBarSectionName.visible.rawValue
        let clock = TestClock()
        let start = ContinuousClock.now
        let manager = Self.managerAfterDrag(clock: clock, start: start)
        clock.now = start + .seconds(2)
        manager.barSettling.note(.screensWoke)
        manager.mirrorSavedSectionOrderIfSettled(from: Self.reseated, displays: Self.displays)
        #expect(manager.savedSectionOrder[key] == Self.authored)
        #expect(manager.savedOrderMirrorGate.mirrorIsBehind(userDragEndedAt: start))

        clock.now = start + .seconds(40)
        #expect(!manager.savedOrderMirrorGate.mirrorIsBehind(userDragEndedAt: start))
        manager.mirrorSavedSectionOrderIfSettled(from: Self.reseated, displays: Self.displays)
        #expect(manager.savedSectionOrder[key] == Self.authored, "reseating is not the user's order")
    }

    private static func ids(_ items: [MenuBarItem]) -> [String] {
        items.map(\.uniqueIdentifier)
    }

    /// The bar with the readouts in names' order, left to right.
    private static func bar(_ names: [String]) -> MenuBarItemCache {
        let windows: [String: CGWindowID] = ["memory": 1, "network": 2, "cpu": 3]
        var cache = MenuBarItemCache(displayID: nil)
        cache[.visible] = names.enumerated().map { index, name in
            readout(name, x: 1240 + CGFloat(index) * 30, windowID: windows[name] ?? 9)
        }
        return cache
    }

    /// managerAfterDrag with Hidden revealed on a controller that commits what it is handed.
    private static func managerRevealingHidden(
        clock: TestClock,
        start: ContinuousClock.Instant
    ) -> (MenuBarItemManager, RecordingSectionController) {
        let manager = managerAfterDrag(clock: clock, start: start)
        let controller = RecordingSectionController(order: [.visible: authored])
        controller.revealedSection = .hidden
        controller.commitsOrders = true
        manager.host.sectionController = { controller }
        return (manager, controller)
    }

    /// A ⌘-drag ending at end that left the bar as cache shows it, recorded at the settle 1.5 s later.
    private static func drag(
        _ manager: MenuBarItemManager,
        leaving cache: MenuBarItemCache,
        clock: TestClock,
        endingAt end: ContinuousClock.Instant,
        displays: [CGRect] = Self.displays
    ) {
        manager.lastUserMenuBarDragEnd = end
        manager.itemCache = cache
        clock.now = end + .milliseconds(1500)
        manager.recordUserDragOrder(displays: displays)
    }

    @Test("A Command-drag made while Hidden is revealed records its order at once, and a mirror 40 s later keeps it")
    func dragDuringRevealIsRecordedAtOnce() {
        let key = MenuBarSectionName.visible.rawValue
        let clock = TestClock()
        let start = ContinuousClock.now
        let (manager, controller) = Self.managerRevealingHidden(clock: clock, start: start)
        let dragged = Self.ids([Self.memory, Self.cpu, Self.network])
        Self.drag(manager, leaving: Self.bar(["memory", "cpu", "network"]), clock: clock, endingAt: start)
        #expect(manager.savedSectionOrder[key] == dragged)
        #expect(controller.sectionItemOrder[.visible] == dragged)

        // The reveal closes, and macOS reseats the readouts network, memory, cpu before the next mirror.
        controller.revealedSection = nil
        clock.now = start + .seconds(40)
        let mirrored = manager.mirrorSavedSectionOrderIfSettled(from: Self.reseated, displays: Self.displays)
        #expect(mirrored)
        #expect(manager.savedSectionOrder[key] == dragged)
    }

    @Test("Of two Command-drags in a row the second one's order is kept")
    func secondDragWins() {
        let key = MenuBarSectionName.visible.rawValue
        let clock = TestClock()
        let start = ContinuousClock.now
        let (manager, controller) = Self.managerRevealingHidden(clock: clock, start: start)
        Self.drag(manager, leaving: Self.bar(["memory", "cpu", "network"]), clock: clock, endingAt: start)
        Self.drag(manager, leaving: Self.bar(["network", "memory", "cpu"]), clock: clock, endingAt: start + .seconds(3))
        let second = Self.ids([Self.network, Self.memory, Self.cpu])
        #expect(manager.savedSectionOrder[key] == second)

        controller.revealedSection = nil
        clock.now = start + .seconds(40)
        let mirrored = manager.mirrorSavedSectionOrderIfSettled(from: Self.bar(["cpu", "network", "memory"]), displays: Self.displays)
        #expect(mirrored)
        #expect(manager.savedSectionOrder[key] == second)
        #expect(controller.sectionItemOrder[.visible] == second)
    }

    @Test("A Visible Layout edit after a Command-drag is the order a later mirror saves")
    func layoutEditAfterDragIsKept() {
        let key = MenuBarSectionName.visible.rawValue
        let clock = TestClock()
        let start = ContinuousClock.now
        let (manager, controller) = Self.managerRevealingHidden(clock: clock, start: start)
        Self.drag(manager, leaving: Self.bar(["memory", "cpu", "network"]), clock: clock, endingAt: start)

        // In Layout the user puts network first; the controller reports its commit back, as the kit does.
        let layout = [Self.network, Self.cpu, Self.memory]
        controller.setLaneOrder(from: layout, for: .visible)
        manager.mirrorSectionOrderNow(controller.sectionItemOrder[.visible] ?? [], for: .visible)

        // The bar has not taken the edit yet and still shows the drag's order.
        controller.revealedSection = nil
        clock.now = start + .seconds(40)
        let mirrored = manager.mirrorSavedSectionOrderIfSettled(from: Self.bar(["memory", "cpu", "network"]), displays: Self.displays)
        #expect(mirrored)
        #expect(manager.savedSectionOrder[key] == Self.ids(layout))
    }

    @Test("A Command-drag whose frames cannot be read records nothing")
    func unreadableDragRecordsNothing() {
        let key = MenuBarSectionName.visible.rawValue
        let second = CGRect(x: 1728, y: 0, width: 1920, height: 1080)
        var midLayout = Self.bar(["memory", "cpu", "network"])
        midLayout[.visible][0] = Self.readout("memory", x: 0, windowID: 1)
        var twoBars = Self.bar(["memory", "cpu", "network"])
        twoBars[.visible][2] = Self.readout("network", x: 2000, windowID: 2)
        for (cache, displays) in [(midLayout, Self.displays), (twoBars, Self.displays + [second])] {
            let clock = TestClock()
            let start = ContinuousClock.now
            let (manager, controller) = Self.managerRevealingHidden(clock: clock, start: start)
            Self.drag(manager, leaving: cache, clock: clock, endingAt: start, displays: displays)
            #expect(manager.savedSectionOrder[key] == Self.authored)
            #expect(controller.observedOrders.isEmpty)
        }
    }

    @Test("A Command-drag recorded while Hidden is revealed survives a quit")
    func recordedDragSurvivesQuit() {
        let clock = TestClock()
        let start = ContinuousClock.now
        let (manager, _) = Self.managerRevealingHidden(clock: clock, start: start)
        Self.drag(manager, leaving: Self.bar(["memory", "cpu", "network"]), clock: clock, endingAt: start)
        // The next launch reads the saved order back from defaults.
        let relaunched = MenuBarItemManager()
        relaunched.loadSavedSectionOrder()
        #expect(relaunched.savedSectionOrder[MenuBarSectionName.visible.rawValue] == Self.ids([Self.memory, Self.cpu, Self.network]))
    }

    @Test("New items keep the bar's slots; known ones keep the saved order")
    func newItemsKeepTheirSlots() {
        let key = MenuBarSectionName.visible.rawValue
        let manager = MenuBarItemManager()
        manager.host.isNativeHidingActive = { true }
        manager.savedSectionOrder = [key: Self.authored]
        let fresh = "com.example.new:Item-0"
        let mirrored = [Self.memory.uniqueIdentifier, fresh, Self.network.uniqueIdentifier, Self.cpu.uniqueIdentifier]
        let kept = manager.keepingAuthoredOrder([key: mirrored])[key]
        #expect(kept == [Self.cpu.uniqueIdentifier, fresh, Self.memory.uniqueIdentifier, Self.network.uniqueIdentifier])
    }

    /// The saved Hidden order after a Layout reorder put cpu first, mirrored from a cache that still files
    /// the group in its last snapshot's order, as it does for an app Native hiding switched off.
    private static func savedHiddenAfterMirror(native: Bool) -> [String]? {
        let key = MenuBarSectionName.hidden.rawValue
        let manager = MenuBarItemManager()
        manager.host.isNativeHidingActive = { native }
        manager.savedSectionOrder = [key: authored]
        var cache = MenuBarItemCache(displayID: nil)
        cache[.hidden] = MenuBarItem.sortByLeadingEdge([cpu, memory, network])
        manager.mirrorSavedSectionOrderIfSettled(from: cache, displays: displays)
        manager.mirrorSavedSectionOrderIfSettled(from: cache, displays: displays)
        return manager.savedSectionOrder[key]
    }

    @Test("Under Native hiding a reorder inside a hidden group survives the mirror")
    func nativeKeepsHiddenOrder() {
        #expect(Self.savedHiddenAfterMirror(native: true) == Self.authored)
        #expect(Self.savedHiddenAfterMirror(native: false) == [Self.memory, Self.network, Self.cpu].map(\.uniqueIdentifier))
    }

    @Test("Hidden items the saved order lacks keep the slots the mirror gave them")
    func hiddenNewItemsKeepTheirSlots() {
        let key = MenuBarSectionName.hidden.rawValue
        let manager = MenuBarItemManager()
        manager.host.isNativeHidingActive = { true }
        manager.savedSectionOrder = [key: Self.authored]
        let fresh = "com.example.new:Item-0"
        let mirrored = [Self.memory.uniqueIdentifier, fresh, Self.network.uniqueIdentifier, Self.cpu.uniqueIdentifier]
        let kept = manager.keepingAuthoredOrder([key: mirrored])[key]
        #expect(kept == [Self.cpu.uniqueIdentifier, fresh, Self.memory.uniqueIdentifier, Self.network.uniqueIdentifier])
    }
}
