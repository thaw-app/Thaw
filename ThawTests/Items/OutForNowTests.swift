//
//  OutForNowTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// iStat Menus saved in Visible and concealed by overflow. Opened from the Thaw Bar it comes out left of Thaw's icon.
@MainActor
@Suite("A Visible app that did not fit comes out left of Thaw's icon for a moment", .scratchDefaults)
struct OutForNowTests {
    private static let istat = "com.bjango.istatmenus.status"
    private static let key = MenuBarSectionName.visible.rawValue
    private static let displays = [CGRect(x: 0, y: 0, width: 1728, height: 1117)]

    // MARK: Rows

    private static let group = ["cpu", "memory", "network"]
    /// Weights grow toward the left. The Hidden divider is at 520, two hidden apps beyond it.
    private static let rows = [
        "farDivider": 700, "hiddenA": 560, "hiddenB": 521, "hidden": 520, "thaw": 500,
        "cpu": 480, "memory": 470, "network": 460, "onePassword": 440, "clock": 100,
    ]
    private static let visible = ["thaw", "cpu", "memory", "network", "onePassword", "clock"]

    private static func leftSeats(_ weights: [String: Int], far: Int? = 700) -> [String: Int]? {
        NativeRevealSeats.leftSeats(order: group, weights: weights, divider: 520, farDivider: far, ascending: false)
    }

    private static func leftToRight(_ weights: [String: Int]) -> [String] {
        weights.sorted { $0.value > $1.value }.map(\.key)
    }

    @Test("The whole group is seated between the dividers in saved order, and no other row moves")
    func groupIsSeatedLeft() throws {
        let seats = try #require(Self.leftSeats(Self.rows))
        #expect(Set(seats.keys) == Set(Self.group))
        let table = Self.rows.merging(seats) { $1 }
        #expect(Set(table.values).count == table.count)
        #expect(Self.leftToRight(table) == ["farDivider", "hiddenA", "cpu", "memory", "network", "hiddenB", "hidden", "thaw", "onePassword", "clock"])
    }

    @Test("Weights that grow toward the right are seated on the same side")
    func ascendingTable() throws {
        let mirrored = Self.rows.mapValues { 1000 - $0 }
        let seats = try #require(NativeRevealSeats.leftSeats(order: Self.group, weights: mirrored, divider: 480, farDivider: 300, ascending: true))
        let table = mirrored.merging(seats) { $1 }
        #expect(table.sorted { $0.value < $1.value }.map(\.key) == ["farDivider", "hiddenA", "cpu", "memory", "network", "hiddenB", "hidden", "thaw", "onePassword", "clock"])
    }

    @Test("A second click writes nothing, also after another hidden app was seated beside the divider")
    func seatedOnce() throws {
        var table = try Self.rows.merging(#require(Self.leftSeats(Self.rows))) { $1 }
        #expect(Self.leftSeats(table)?.isEmpty == true)
        table["hiddenB"] = 530
        #expect(Self.leftSeats(table)?.isEmpty == true)
    }

    @Test("Overflow bringing the app back restores the saved order, and the next click seats it left again")
    func roundTrip() throws {
        let left = try Self.rows.merging(#require(Self.leftSeats(Self.rows))) { $1 }
        let back = try #require(NativeRevealSeats.returnSeats(
            order: Self.visible, returning: Set(Self.group), weights: left, divider: 520, ascending: false, constraints: .init(fixed: ["clock"], occupied: [521, 560, 700])
        ))
        let table = left.merging(back) { $1 }
        #expect(Self.leftToRight(table).suffix(6) == Self.visible)
        #expect(Self.leftSeats(table)?.count == 3)
    }

    @Test("A group split around the icon, shuffled or parked is seated whole; a band without room is refused")
    func oddTables() {
        #expect(Self.leftSeats(Self.rows.merging(["cpu": 540]) { $1 })?.count == 3)
        #expect(Self.leftSeats(Self.rows.merging(["cpu": 530, "memory": 540, "network": 535]) { $1 })?.count == 3)
        let parked = NativeRevealSeats.leftSeats(order: ["cpu"], weights: ["cpu": 100_050], divider: 520, farDivider: nil, ascending: false) { $0 > 100_000 }
        #expect(parked == ["cpu": 521])
        #expect(Self.leftSeats(Self.rows, far: 523) == nil)
        // A stranded Always Hidden divider bounds nothing.
        #expect(Self.leftSeats(Self.rows, far: 510)?.count == 3)
    }

    @Test("Two copies of one item share a row and are not seated on every click")
    func doubledItem() {
        #expect(NativeRevealSeats.leftSeats(order: ["cpu", "cpu"], weights: ["cpu": 530], divider: 520, farDivider: nil, ascending: false)?.isEmpty == true)
    }

    // MARK: The saved order

    private static func item(_ name: String, bundle: String = istat, x: CGFloat, windowID: CGWindowID) -> MenuBarItem {
        ItemsFixture.item(name, tag: MenuBarItemTag(namespace: .string(bundle), title: name), x: x, y: 4.5, width: 30, windowID: windowID, ownerPID: 500, sourcePID: 500)
    }

    private static func icon(x: CGFloat) -> MenuBarItem {
        ItemsFixture.item(ControlItemIdentifier.visible.rawValue, tag: .visibleControlItem, x: x, y: 4.5, width: 24, windowID: 1, ownerPID: 501, sourcePID: 501)
    }

    private static let saved = [icon(x: 0), item("one", bundle: "com.example.one", x: 0, windowID: 5), item("cpu", x: 0, windowID: 2), item("memory", x: 0, windowID: 3), item("two", bundle: "com.example.two", x: 0, windowID: 6)]
        .map(\.uniqueIdentifier)

    private static func manager(native: Bool = true, concealed: Bool = true) -> (MenuBarItemManager, RecordingSectionController) {
        let manager = MenuBarItemManager()
        let controller = RecordingSectionController(order: [.visible: saved])
        for identifier in saved {
            controller.authoredSections[identifier] = .visible
        }
        controller.commitsOrders = true
        controller.overflowHiddenIdentifiers = concealed ? Set(saved.filter { $0.hasPrefix(istat) }) : []
        manager.host.isNativeHidingActive = { native }
        manager.host.sectionController = { controller }
        manager.savedSectionOrder = [key: saved]
        return (manager, controller)
    }

    /// The bar with cpu shown for a click. macOS draws memory along with it, but only cpu was revealed.
    private static func bar(cpuX: CGFloat = 1100, oneX: CGFloat = 1230, twoX: CGFloat = 1260) -> MenuBarItemCache {
        var cache = MenuBarItemCache(displayID: nil)
        cache[.visible] = MenuBarItem.sortByLeadingEdge([
            icon(x: 1200), item("cpu", x: cpuX, windowID: 2),
            item("one", bundle: "com.example.one", x: oneX, windowID: 5), item("two", bundle: "com.example.two", x: twoX, windowID: 6),
        ])
        cache[.hidden] = [item("memory", x: 1130, windowID: 3)]
        return cache
    }

    @Test("Standing left of the icon is not recorded as the app's place, by a mirror or in a profile")
    func shownPlaceIsNotRecorded() {
        let (manager, _) = Self.manager()
        #expect(manager.computeSectionOrder(from: Self.bar())[Self.key] == Self.saved)
        // Overflow does not conceal it: then the bar's order is what a profile takes, as before.
        let (other, _) = Self.manager(concealed: false)
        #expect(other.computeSectionOrder(from: Self.bar())[Self.key] != Self.saved)
    }

    @Test("Command-dragging another icon meanwhile records that icon alone")
    func dragOfAnotherIcon() {
        let (manager, _) = Self.manager()
        manager.lastUserMenuBarDragEnd = .now
        manager.mirrorSavedSectionOrderIfSettled(from: Self.bar(oneX: 1260, twoX: 1230), placedByUser: true, displays: Self.displays)
        let order = manager.savedSectionOrder[Self.key] ?? []
        #expect(order.first == Self.saved[0])
        #expect(order.filter { !$0.hasPrefix(Self.istat) } == [Self.saved[0], Self.saved[4], Self.saved[1]])
        #expect(order.filter { $0.hasPrefix(Self.istat) } == [Self.saved[2], Self.saved[3]])
    }

    @Test("Only the shown apps left of the icon keep their slots; an item dragged right of it does not")
    func draggedAcross() {
        let isOut = { (identifier: String) in identifier.hasPrefix(Self.istat) }
        let left = MenuBarItemManager.identifiersLeftForNow(in: Self.saved, shown: Self.bar()[.visible], isOutForNow: isOut)
        #expect(left == [Self.saved[2], Self.saved[3]])
        let dragged = MenuBarItemManager.identifiersLeftForNow(in: Self.saved, shown: Self.bar(cpuX: 1300)[.visible], isOutForNow: isOut)
        #expect(dragged.isEmpty)
    }

    @Test("Only Native hiding, a concealed app and an item saved in Visible count, and none once overflow let go")
    func whatCounts() {
        let (manager, controller) = Self.manager()
        #expect(manager.isOutForNow(Self.saved[2]))
        #expect(!manager.isOutForNow(Self.saved[1]))
        controller.authoredSections[Self.saved[2]] = .hidden
        #expect(!manager.isOutForNow(Self.saved[2]))
        controller.overflowHiddenIdentifiers = []
        #expect(!manager.isOutForNow(Self.saved[3]))
        #expect(!Self.manager(native: false).0.isOutForNow(Self.saved[2]))
    }

    // MARK: Coming back

    @Test("A pass does not bring the app back while it is shown for a click, nor measure the bar's room")
    func heldWhileShown() {
        let (manager, controller) = Self.manager()
        manager.itemCache = Self.bar()
        let concealed = controller.overflowHiddenIdentifiers
        // cpu was revealed, memory is only drawn along with it.
        controller.effectivelyConcealedIdentifiers = [Self.saved[3]]
        #expect(manager.overflowedAppsShown == [Self.istat])
        let pass = {
            RepairOrchestrator().writeNow(.overflowRebalance, cause: .cachePublished) { permit in
                manager.overflowReturnsHeldForSeating(planned: [], controller: controller, permit: permit)
            }
        }
        #expect(pass() == concealed)
        controller.effectivelyConcealedIdentifiers = concealed
        #expect(manager.overflowedAppsShown.isEmpty)
        // With a section open the app is on the bar with all the hidden ones, as before.
        controller.effectivelyConcealedIdentifiers = []
        controller.revealedSection = .hidden
        #expect(manager.overflowedAppsShown.isEmpty)
    }

    @Test("A hidden item and an overflowed one come out left; one that made room goes back to its place")
    func whereItComesOut() {
        let (manager, controller) = Self.manager()
        let cpu = Self.item("cpu", x: 0, windowID: 2)
        let one = Self.item("one", bundle: "com.example.one", x: 0, windowID: 5)
        #expect(manager.comesOutLeft(cpu))
        #expect(!manager.comesOutLeft(one))
        manager.overflowRevealRoom.added = [cpu.uniqueIdentifier]
        #expect(!manager.comesOutLeft(cpu))
        controller.authoredSections[one.uniqueIdentifier] = .hidden
        #expect(manager.comesOutLeft(one))
    }

    @Test("The room for an overflowed app counts its items the cache lacks")
    func roomCountsMissingItems() {
        let (manager, controller) = Self.manager()
        manager.itemCache[.hidden] = [Self.item("memory", x: 0, windowID: 3)]
        let memory = Self.item("memory", x: 0, windowID: 3)
        let one = manager.overflowChargedWidth(memory.uniqueIdentifier) + OverflowSlackCheck.gapPerItem
        let free = (one + OverflowReturnHysteresis.margin) * 1.5
        #expect(!manager.fits(memory, inFree: free))
        controller.overflowHiddenIdentifiers = []
        #expect(manager.fits(memory, inFree: free))
    }
}
