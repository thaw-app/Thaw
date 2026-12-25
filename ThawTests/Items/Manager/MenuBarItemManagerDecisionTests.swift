//
//  MenuBarItemManagerDecisionTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// Which app launches hold the move pass until their item re-pairs. Each launch is weighed as it
/// arrives, so a tracked relaunch followed within the second by another app still settles the bar.
@Suite("App launch settle")
struct AppLaunchSettleTests {
    private static let known: Set<String> = ["com.example.tracked:Item-0", "com.example.other-tracked:Clock"]

    @Test("A relaunch of an app Thaw tracks an item for settles on its bundle ID")
    func trackedAppSettles() {
        #expect(MenuBarItemManager.launchSettle(bundleID: "com.example.tracked", knownIdentifiers: Self.known)
            == .appLaunched(bundleID: "com.example.tracked"))
    }

    @Test("An app with no tracked item, or with no bundle ID, starts no settle")
    func untrackedAppDoesNotSettle() {
        #expect(MenuBarItemManager.launchSettle(bundleID: "com.example.unrelated", knownIdentifiers: Self.known) == nil)
        #expect(MenuBarItemManager.launchSettle(bundleID: nil, knownIdentifiers: Self.known) == nil)
    }

    @Test("An app that let the wait run out twice in a row starts no settle until its item is seen again")
    @MainActor
    func appWithoutItsItemDoesNotSettle() {
        let app = "com.example.tracked"
        let sightings = CacheSightings()
        func settle() -> BarSettling.Disturbance? {
            MenuBarItemManager.launchSettle(bundleID: app, knownIdentifiers: Self.known, isNoShow: sightings.launchesWithoutItem(app))
        }
        sightings.recordMissedLaunch(of: [app])
        #expect(settle() != nil, "An app that restarts itself can miss one wait")
        sightings.recordMissedLaunch(of: [app])
        #expect(settle() == nil)

        let tag = MenuBarItemTag(namespace: .string(app), title: "Item", windowID: 5)
        sightings.recordPublished([ItemsFixture.item("Item", tag: tag, x: 10, height: 22, windowID: 5, ownerPID: 1, sourcePID: 2)])
        #expect(settle() != nil)
    }

    @Test("A bundle ID that only starts like a tracked one isn't taken for it")
    func prefixIsNotAMatch() {
        #expect(MenuBarItemManager.launchSettle(bundleID: "com.example.track", knownIdentifiers: Self.known) == nil)
    }
}

/// Most processes that start and quit have no menu bar item, and rereading every icon for each of them kept Thaw busy.
@Suite("Rescans after apps start and quit")
struct AppChangeRescanTests {
    @Test("A command-line tool that is gone, or that shows nothing, causes no early rescan")
    func backgroundToolsAreSkipped() {
        for rescan in [MenuBarItemManager.LaunchRescan.first, .second, .last] {
            #expect(!rescan.isWorth(isTerminated: true, isBackgroundOnly: false))
            #expect(rescan.isWorth(isTerminated: false, isBackgroundOnly: false))
        }
        #expect(!MenuBarItemManager.LaunchRescan.first.isWorth(isTerminated: false, isBackgroundOnly: true))
        #expect(!MenuBarItemManager.LaunchRescan.second.isWorth(isTerminated: false, isBackgroundOnly: true))
        #expect(MenuBarItemManager.LaunchRescan.last.isWorth(isTerminated: false, isBackgroundOnly: true))
    }

    @Test("A read without Thaw's icon is not compared with a cache that has it")
    func fullScreenReads() {
        func item(_ tag: MenuBarItemTag) -> MenuBarItem {
            MenuBarItem(tag: tag, windowID: 1, ownerPID: 100, sourcePID: 100, bounds: .zero, title: nil, isOnScreen: true)
        }
        let icon = item(.visibleControlItem)
        let other = item(MenuBarItemTag(namespace: .string("com.example.other"), title: "Item-0"))
        #expect(!MenuBarItemManager.isWholeBar([other], cached: [icon, other]))
        #expect(MenuBarItemManager.isWholeBar([icon], cached: [icon, other]))
        #expect(MenuBarItemManager.isWholeBar([other], cached: []))
    }

    @Test("A quit matters when the app owned, supplied or is remembered for an item")
    func quitsThatMatter() {
        let item = MenuBarItem(
            tag: MenuBarItemTag(namespace: .string("com.example.owner"), title: "Item-0"),
            windowID: 1, ownerPID: 100, sourcePID: 200, bounds: .zero, title: nil, isOnScreen: true
        )
        func matters(_ pid: pid_t, _ bundleID: String?) -> Bool {
            MenuBarItemManager.ownsMenuBarItems(
                pid: pid, bundleID: bundleID, items: [item], knownIdentifiers: ["com.example.tracked:Item-0"]
            )
        }
        #expect(matters(100, nil))
        #expect(matters(200, "com.example.helper"))
        #expect(matters(300, "com.example.tracked"))
        #expect(!matters(300, "com.example.unrelated"))
        #expect(!matters(300, nil))
    }
}

/// A partial scan publishes the cache but leaves the saved-order mirror and overflow balancing to a
/// complete one, which still owes them when it finds the same cache.
@Suite("Partial scan follow-up")
struct PartialScanFollowUpTests {
    @Test("A complete scan that finds a partial scan's cache unchanged runs the work it left")
    func completeScanRunsDeferredWork() {
        #expect(MenuBarItemManager.unchangedCacheOwesDeferredWork(observationOnly: false, awaitsFullScan: true))
    }

    @Test("An unchanged cache owes nothing after a complete scan, and a partial scan never runs the work")
    func nothingOwed() {
        #expect(!MenuBarItemManager.unchangedCacheOwesDeferredWork(observationOnly: false, awaitsFullScan: false))
        #expect(!MenuBarItemManager.unchangedCacheOwesDeferredWork(observationOnly: true, awaitsFullScan: true))
    }

    @Test("A coalesced rerun on an unchanged bar reads it again only for a deferred overflow rebalance a fresh read can consume")
    func coalescedRerunReadsForDeferredRebalance() {
        #expect(MenuBarItemManager.coalescedRerunTakesPass(signatureChanged: true, pendingDeferredRebalance: false, hasFreshKnownInventory: false))
        #expect(MenuBarItemManager.coalescedRerunTakesPass(signatureChanged: false, pendingDeferredRebalance: true, hasFreshKnownInventory: true))
        #expect(!MenuBarItemManager.coalescedRerunTakesPass(signatureChanged: false, pendingDeferredRebalance: true, hasFreshKnownInventory: false))
        #expect(!MenuBarItemManager.coalescedRerunTakesPass(signatureChanged: false, pendingDeferredRebalance: false, hasFreshKnownInventory: true))
    }

    @MainActor
    @Test(
        "A complete scan settles what a partial one left, and frees saves held longer than ten seconds",
        .scratchDefaults,
        arguments: [(Duration.seconds(11), false), (Duration.zero, true)]
    )
    func completeScanReleasesAStaleHold(age: Duration, stillHeld: Bool) {
        let manager = MenuBarItemManager()
        // A settling bar keeps the pass from saving an order or judging which apps are missing.
        manager.barSettling.holdForTesting()
        defer { manager.barSettling.releaseForTesting() }
        manager.publishedCacheAwaitsFullScan = true
        manager.isRestoringItemOrder = true
        manager.isRestoringItemOrderTimestamp = ContinuousClock.now - age
        let dividers = ControlItemPair(hidden: StrandSelectionTests.hiddenDivider(x: 300), alwaysHidden: nil)

        manager.finishPublishedCache(
            MenuBarItemManager.CacheContext(controlItems: dividers, displayID: nil),
            running: RunningApplicationSnapshot(processIDs: [], bundleIdentifiers: [])
        )

        #expect(!manager.publishedCacheAwaitsFullScan)
        #expect(manager.isRestoringItemOrder == stillHeld)
        #expect((manager.isRestoringItemOrderTimestamp != nil) == stillHeld)
    }

    @MainActor
    @Test("An unchanged read runs the work a partial scan left, and counts as a sighting either way", .scratchDefaults, arguments: [true, false])
    func unchangedRead(awaitsFullScan: Bool) {
        let manager = MenuBarItemManager()
        manager.barSettling.holdForTesting()
        defer { manager.barSettling.releaseForTesting() }
        manager.publishedCacheAwaitsFullScan = awaitsFullScan
        let item = ItemsFixture.item("Unchanged-\(awaitsFullScan)")
        let dividers = ControlItemPair(hidden: StrandSelectionTests.hiddenDivider(x: 300), alwaysHidden: nil)
        var context = MenuBarItemManager.CacheContext(controlItems: dividers, displayID: nil)
        context.cache[.visible] = [item]

        manager.handleUnchangedCache(context, running: RunningApplicationSnapshot(processIDs: [], bundleIdentifiers: []), observationOnly: false)

        #expect(!manager.publishedCacheAwaitsFullScan)
        #expect(CacheSightings.shared.lastInCache(item.uniqueIdentifier) != nil)
    }
}

/// A pending visible edit is retired only from a read that has the items it orders.
@Suite("Order confirmation coverage")
struct OrderConfirmationCoverageTests {
    private static func item(_ bundleID: String) -> MenuBarItem {
        ItemsFixture.item("Item-0", tag: MenuBarItemTag(namespace: .string(bundleID), title: "Item-0", windowID: 1), x: 0, ownerPID: 1, sourcePID: 1)
    }

    private static let a = item("com.example.a")
    private static let b = item("com.example.b")
    private static let order = [a.uniqueIdentifier, b.uniqueIdentifier]

    @Test("A read that missed one of the ordered items the cache has can't confirm the order")
    func shortReadIsMissing() {
        let missed = MenuBarItemManager.desiredItemsMissing(from: [Self.a], desiredOrder: Self.order, cached: [Self.a, Self.b])
        #expect(missed == [Self.b.uniqueIdentifier])
    }

    @Test("A read with every ordered item is complete")
    func fullReadIsComplete() {
        #expect(MenuBarItemManager.desiredItemsMissing(from: [Self.b, Self.a], desiredOrder: Self.order, cached: [Self.a, Self.b]).isEmpty)
    }

    @Test("An ordered item the cache doesn't have either, such as a closed app's, isn't expected")
    func closedAppIsNotExpected() {
        #expect(MenuBarItemManager.desiredItemsMissing(from: [Self.a], desiredOrder: Self.order, cached: [Self.a]).isEmpty)
    }

    @MainActor
    @Test("An order is confirmed only by a read that has all its items, in that order")
    func confirmsOnlyACompleteOrderedRead() {
        let first = ItemsFixture.item("First", x: 100, y: 3, windowID: 1)
        let second = ItemsFixture.item("Second", x: 130, y: 3, windowID: 2)
        let manager = MenuBarItemManager()
        manager.itemCache[.hidden] = [first, second]
        let controller = RecordingSectionController()
        func confirmed(_ order: [MenuBarItem], reading items: [MenuBarItem]) -> Bool {
            manager.liveOrderConfirmed(order.map(\.uniqueIdentifier), section: .hidden, controller: controller, items: items)
        }

        #expect(confirmed([first, second], reading: [first, second]))
        #expect(!confirmed([second, first], reading: [first, second]))
        #expect(!confirmed([first, second], reading: [first]))
    }
}

@MainActor
struct StartupRepairSchedulingTests {
    @Test func startupRestrictionChangesDoNotQueueRepairs() {
        let manager = MenuBarItemManager()
        manager.barSettling.holdForTesting()
        defer {
            manager.barSettling.releaseForTesting()
            manager.restrictionRepairSchedule.task?.cancel()
        }

        manager.noteRestrictionChange()
        manager.noteRestrictionChange()

        #expect(manager.restrictionRepairSchedule.task == nil)
    }

    @Test func startupNormalizationDoesNotQueueARewrite() {
        let manager = MenuBarItemManager()
        manager.barSettling.holdForTesting()
        defer {
            manager.barSettling.releaseForTesting()
            manager.structuralNormalizationTask?.cancel()
        }

        manager.scheduleStructuralNormalization(cause: .settled)

        #expect(manager.structuralNormalizationTask == nil)
    }

    @Test func settledStartupCanScheduleRepairsAgain() {
        let manager = MenuBarItemManager()
        manager.barSettling.holdForTesting()
        manager.noteRestrictionChange()
        manager.barSettling.releaseForTesting()
        defer {
            manager.restrictionRepairSchedule.task?.cancel()
            manager.structuralNormalizationTask?.cancel()
        }

        manager.noteRestrictionChange()
        manager.scheduleStructuralNormalization(cause: .settled)

        #expect(manager.restrictionRepairSchedule.task != nil)
        #expect(manager.structuralNormalizationTask != nil)
    }
}

/// A restriction reflow moves every item for a moment, so the saved layout is not laid back over it.
@MainActor
@Suite("Saved layout during a restriction reflow", .scratchDefaults)
struct RestrictionReflowLayoutTests {
    @Test("The saved layout stands down inside the reflow window and asks to be tried again")
    func savedLayoutWaitsOutTheReflow() async {
        let manager = MenuBarItemManager()
        defer { manager.restrictionRepairSchedule.task?.cancel() }
        manager.savedSectionOrder = [MenuBarSectionName.visible.rawValue: ["com.example.one"]]

        manager.noteRestrictionChange()
        let applied = await manager.applySavedLayout(items: [])

        #expect(!applied)
        #expect(manager.repairs.ledger.causesWaiting(for: .deferredLayoutReconcile) == [.layoutApplyBlocked])
    }
}

/// Pressing a hidden item shows it first. Handing that reveal back must leave an item a module holds shown.
@MainActor
@Suite("Press reveal hand-back")
struct PressRevealHandBackTests {
    private let identifier = "com.example:Item-0"

    private func holds(holding: Bool) -> HeldItemReveals {
        let holds = HeldItemReveals(reveal: { _ in }, conceal: { _ in })
        if holding {
            holds.hold(identifier, for: "triggers")
        }
        return holds
    }

    @Test("A press that opened the menu schedules the conceal, and a failed one conceals at once")
    func unheldItemIsHandedBack() {
        let controller = RecordingSectionController()
        MenuBarItemManager.handBackPressReveal(identifier, pressed: true, controller: controller, holds: holds(holding: false))
        MenuBarItemManager.handBackPressReveal(identifier, pressed: false, controller: controller, holds: holds(holding: false))

        #expect(controller.scheduledConceals == [identifier])
        #expect(controller.immediateConceals == [identifier])
    }

    @Test("A held item stays shown whether the press opened its menu or not")
    func heldItemStaysShown() {
        let controller = RecordingSectionController()
        MenuBarItemManager.handBackPressReveal(identifier, pressed: true, controller: controller, holds: holds(holding: true))
        MenuBarItemManager.handBackPressReveal(identifier, pressed: false, controller: controller, holds: holds(holding: true))

        #expect(controller.scheduledConceals.isEmpty)
        #expect(controller.immediateConceals.isEmpty)
    }
}
