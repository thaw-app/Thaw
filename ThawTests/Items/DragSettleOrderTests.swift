//
//  DragSettleOrderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// What a ⌘-drag's Visible order becomes when something else happens inside the 1.5 s settle before
/// the drag is recorded: a quit, an arrival, a bar still settling, a Layout Done or a profile.
@MainActor
@Suite("A Command-drag's order across its settle", .scratchDefaults)
struct DragSettleOrderTests {
    private static let displays = [CGRect(x: 0, y: 0, width: 1728, height: 1117)]
    private static let key = MenuBarSectionName.visible.rawValue
    private static let windows: [String: CGWindowID] = ["alpha": 1, "beta": 2, "gamma": 3, "delta": 4]

    /// The bar with the named items, one app each, left to right.
    private static func bar(_ names: [String]) -> MenuBarItemCache {
        var cache = MenuBarItemCache(displayID: nil)
        cache[.visible] = names.enumerated().map { index, name in
            let window = windows[name] ?? 9
            return ItemsFixture.item(
                name, x: 1240 + CGFloat(index) * 30, y: 4.5, width: 30,
                windowID: window, ownerPID: 500 + pid_t(window), sourcePID: 500 + pid_t(window)
            )
        }
        return cache
    }

    private static func ids(_ names: [String]) -> [String] {
        bar(names)[.visible].map(\.uniqueIdentifier)
    }

    /// A manager on the test clock, under Native hiding, whose saved Visible order is alpha, beta, gamma.
    private static func manager(clock: TestClock) -> MenuBarItemManager {
        let manager = MenuBarItemManager(barSettling: BarSettling(now: { clock.now }))
        manager.host.isNativeHidingActive = { true }
        manager.savedSectionOrder = [key: ids(["alpha", "beta", "gamma"])]
        return manager
    }

    /// manager on a controller that commits what it is handed, optionally with Hidden revealed.
    private static func managerWithController(
        clock: TestClock,
        revealing: MenuBarSectionName? = nil
    ) -> (MenuBarItemManager, RecordingSectionController) {
        let manager = manager(clock: clock)
        let controller = RecordingSectionController(order: [.visible: ids(["alpha", "beta", "gamma"])])
        controller.revealedSection = revealing
        controller.commitsOrders = true
        manager.host.sectionController = { controller }
        return (manager, controller)
    }

    @Test("A Command-drag read at quit before its settle is recorded for the next launch")
    func dragReadAtQuitIsRecorded() async {
        let clock = TestClock()
        let start = clock.now
        let manager = Self.manager(clock: clock)
        manager.lastUserMenuBarDragEnd = start
        manager.itemCache = Self.bar(["beta", "alpha", "gamma"])
        // The user quits 0.4 s after the drop, before the settle reads the bar.
        clock.now = start + .milliseconds(400)
        await manager.adoptDragAtQuit(displays: Self.displays, adoptSections: { /* No sections here. */ }, barWasRead: { true })

        let relaunched = MenuBarItemManager()
        relaunched.loadSavedSectionOrder()
        #expect(relaunched.savedSectionOrder[Self.key] == Self.ids(["beta", "alpha", "gamma"]))
    }

    @Test("An app arriving inside a Command-drag's settle keeps the dragged order")
    func arrivalInsideSettleKeepsDrag() {
        let clock = TestClock()
        let start = clock.now
        let manager = Self.manager(clock: clock)
        // A settled mirror before the drag saw the three items.
        let mirroredBefore = manager.mirrorSavedSectionOrderIfSettled(from: Self.bar(["alpha", "beta", "gamma"]), displays: Self.displays)
        #expect(mirroredBefore)

        // The drag puts beta first, and delta's app launches before the settle reads the bar.
        let dragEnd = start + .seconds(1)
        manager.lastUserMenuBarDragEnd = dragEnd
        manager.itemCache = Self.bar(["beta", "alpha", "gamma", "delta"])
        clock.now = dragEnd + .milliseconds(1500)
        manager.recordUserDragOrder(displays: Self.displays)

        let dragged = Self.ids(["beta", "alpha", "gamma", "delta"])
        #expect(manager.savedSectionOrder[Self.key] == dragged)
        // The next mirror reads delta as already there, not as a new arrival.
        #expect(manager.lastMirroredLiveVisibleIdentifiers == Set(dragged))
    }

    @Test("A Command-drag while the bar settles after a launch is recorded from the seated bar once the settle ends")
    func dragWhileSettlingIsRecordedAfterTheSettle() async {
        let clock = TestClock()
        let start = clock.now
        let (manager, controller) = Self.managerWithController(clock: clock)
        // The settle polls a bar on which delta's app is already back, on the test clock.
        manager.barSettling.attach(BarSettling.Host(
            awaitInitialRead: { /* Nothing to wait for. */ },
            sample: {
                clock.now = clock.now.advanced(by: .milliseconds(500))
                return BarSettling.Sample(managedCount: 4, hostReady: true, bundleIDs: ["com.example.delta"])
            },
            didStart: { /* Nothing to call off. */ },
            didSettle: { _ in /* Nothing owed. */ }
        ))
        manager.barSettling.note(.appLaunched(bundleID: "com.example.delta"))
        #expect(manager.barSettling.isSettling)

        // The user drags beta first while the bar is still seating items; read now, it is half seated.
        manager.lastUserMenuBarDragEnd = start
        manager.itemCache = Self.bar(["gamma", "alpha", "beta"])
        clock.now = start + .milliseconds(1500)
        manager.recordUserDragOrder(displays: Self.displays)
        #expect(manager.savedSectionOrder[Self.key] == Self.ids(["alpha", "beta", "gamma"]))
        #expect(controller.observedOrders.isEmpty)

        // Waiting for the settle records the drag from the bar read once it is seated.
        var reread = false
        await manager.recordUserDragOrderOnceSettled(displays: Self.displays) {
            reread = true
            manager.itemCache = Self.bar(["beta", "alpha", "gamma", "delta"])
        }
        #expect(reread)
        #expect(!manager.barSettling.isSettling)
        let saved = manager.savedSectionOrder[Self.key] ?? []
        #expect(saved.filter(Set(Self.ids(["alpha", "beta", "gamma"])).contains) == Self.ids(["beta", "alpha", "gamma"]))
    }

    @Test("A Command-drag on a bar that is not settling is recorded at once, without a second read")
    func dragOnSettledBarIsRecordedAtOnce() async {
        let clock = TestClock()
        let start = clock.now
        let (manager, _) = Self.managerWithController(clock: clock)
        manager.lastUserMenuBarDragEnd = start
        manager.itemCache = Self.bar(["beta", "alpha", "gamma"])
        clock.now = start + .milliseconds(1500)

        var reread = false
        await manager.recordUserDragOrderOnceSettled(displays: Self.displays) { reread = true }
        #expect(!reread)
        #expect(manager.savedSectionOrder[Self.key] == Self.ids(["beta", "alpha", "gamma"]))
    }

    @Test("A Layout Done inside a Command-drag's settle keeps the Layout order")
    func layoutDoneInsideSettleWins() {
        let clock = TestClock()
        let start = clock.now
        let (manager, controller) = Self.managerWithController(clock: clock, revealing: .hidden)
        manager.lastUserMenuBarDragEnd = start
        manager.itemCache = Self.bar(["beta", "alpha", "gamma"])

        // Layout Done 0.5 s after the drop: the controller commits gamma first, and the physical
        // apply scheduleSectionOrderApply starts is still pending when the settle reads the bar.
        clock.now = start + .milliseconds(500)
        controller.setLaneOrder(from: Self.bar(["gamma", "alpha", "beta"])[.visible], for: .visible)
        manager.mirrorSectionOrderNow(controller.sectionItemOrder[.visible] ?? [], for: .visible)
        manager.authoredVisibleOrderPendingPhysicalApply = true

        clock.now = start + .milliseconds(1500)
        manager.recordUserDragOrder(displays: Self.displays)
        let layout = Self.ids(["gamma", "alpha", "beta"])
        #expect(manager.savedSectionOrder[Self.key] == layout)
        #expect(controller.sectionItemOrder[.visible] == layout)
    }

    @Test("A profile applied inside a Command-drag's settle keeps the profile's order")
    func profileInsideSettleWins() {
        let clock = TestClock()
        let start = clock.now
        let (manager, controller) = Self.managerWithController(clock: clock, revealing: .hidden)
        manager.lastUserMenuBarDragEnd = start
        manager.itemCache = Self.bar(["beta", "alpha", "gamma"])
        manager.profileOrderHold = ProfileOrderHold(startedAt: start + .milliseconds(500))

        clock.now = start + .milliseconds(1500)
        manager.recordUserDragOrder(displays: Self.displays)
        #expect(manager.savedSectionOrder[Self.key] == Self.ids(["alpha", "beta", "gamma"]))
        #expect(controller.observedOrders.isEmpty)
    }

    @Test("A profile applied inside a Command-drag's settle, nothing revealed, keeps its order and its hold")
    func profileInsideSettleKeepsItsHold() {
        let clock = TestClock()
        let start = clock.now
        let (manager, _) = Self.managerWithController(clock: clock)
        manager.lastUserMenuBarDragEnd = start
        manager.itemCache = Self.bar(["beta", "alpha", "gamma"])
        manager.profileOrderHold = ProfileOrderHold(startedAt: start + .milliseconds(500))

        clock.now = start + .milliseconds(1500)
        manager.recordUserDragOrder(displays: Self.displays)
        #expect(manager.savedSectionOrder[Self.key] == Self.ids(["alpha", "beta", "gamma"]))
        #expect(manager.profileOrderHold != nil)
    }

    @Test("A profile applied between a Command-drag and a quit keeps its order and its hold")
    func profileBeforeQuitKeepsItsHold() async {
        let clock = TestClock()
        let start = clock.now
        let (manager, _) = Self.managerWithController(clock: clock)
        manager.lastUserMenuBarDragEnd = start
        manager.itemCache = Self.bar(["beta", "alpha", "gamma"])
        manager.profileOrderHold = ProfileOrderHold(startedAt: start + .milliseconds(200))

        clock.now = start + .milliseconds(400)
        await manager.adoptDragAtQuit(displays: Self.displays, adoptSections: { /* No sections here. */ }, barWasRead: { true })
        #expect(manager.savedSectionOrder[Self.key] == Self.ids(["alpha", "beta", "gamma"]))
        #expect(manager.profileOrderHold != nil)
    }

    @Test("A profile applied before the Command-drag does not stop the drag being recorded")
    func profileBeforeDragDoesNotRefuse() {
        let clock = TestClock()
        let start = clock.now
        let (manager, _) = Self.managerWithController(clock: clock, revealing: .hidden)
        manager.profileOrderHold = ProfileOrderHold(startedAt: start - .seconds(5))
        manager.lastUserMenuBarDragEnd = start
        manager.itemCache = Self.bar(["beta", "alpha", "gamma"])

        clock.now = start + .milliseconds(1500)
        manager.recordUserDragOrder(displays: Self.displays)
        #expect(manager.savedSectionOrder[Self.key] == Self.ids(["beta", "alpha", "gamma"]))
    }

    @Test("A quit adopts the drag's sections before it waits for a read, and without one records no order")
    func sectionsAreAdoptedBeforeTheWait() async {
        let clock = TestClock()
        let manager = Self.manager(clock: clock)
        manager.lastUserMenuBarDragEnd = clock.now
        manager.itemCache = Self.bar(["gamma", "beta", "alpha"])
        var isAdopted = false
        var wasAdoptedBeforeTheWait = false
        await manager.adoptDragAtQuit(displays: Self.displays) {
            isAdopted = true
        } barWasRead: {
            wasAdoptedBeforeTheWait = isAdopted
            return false
        }
        #expect(wasAdoptedBeforeTheWait)
        #expect(manager.savedSectionOrder[Self.key] == Self.ids(["alpha", "beta", "gamma"]))
    }

    @Test("A quit during a cache pass that publishes nothing leaves the saved order alone")
    func staleCacheAtQuitIsNotRecorded() async {
        let clock = TestClock()
        let manager = Self.manager(clock: clock)
        manager.lastUserMenuBarDragEnd = clock.now
        // The cache is from before the drag, and the pass that holds the gate does not finish in time.
        manager.itemCache = Self.bar(["gamma", "beta", "alpha"])
        manager.dragMembership.read = {
            ObservedMembership.Dividers(hidden: 200, alwaysHidden: nil, visibleControl: 100).map { .init(weights: [:], dividers: $0) }
        }
        manager.dragMembership.dragStarted()
        manager.manualMembershipTask = Task { /* The settle the quit cuts short. */ }
        clock.now = clock.now.advanced(by: .milliseconds(400))
        let holdsGate = await manager.cacheGate.begin()
        #expect(holdsGate)

        await manager.adoptPendingDragBeforeQuit(displays: Self.displays)
        #expect(manager.savedSectionOrder[Self.key] == Self.ids(["alpha", "beta", "gamma"]))
        #expect(manager.dragMembership.baseline == nil)
    }
}
