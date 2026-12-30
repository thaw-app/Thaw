//
//  DoubledItemsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

/// A saved second copy of an item its app has once is left out of the lists, and a real second item is not.
@Suite("Saved entries for an item listed twice", .scratchDefaults)
struct DoubledItemsTests {
    private static func istat(_ readout: String) -> String {
        "com.bjango.istatmenus.status:com.bjango.istatmenus.\(readout)"
    }

    private static let readouts = ["sensors", "memory", "cpu", "network", "weather"].map(istat)
    private static let copy = istat("sensors:1")
    private static let clock = "com.apple.MenuBarAgent:com.apple.menuextra.clock"
    /// The saved Visible order from the field, shortened.
    private static let saved = readouts + ["com.1password.1password:Item-0", clock, copy]

    @Test("Field: the copy is left out after two whole answers without it, and nothing else does")
    func fieldCase() {
        var items = DoubledItems()
        let start = ContinuousClock.now
        let first = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start)
        let soon = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(1))
        let later = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(6))
        #expect(first.isEmpty)
        #expect(soon.isEmpty)
        #expect(later == [Self.copy])
    }

    @Test("An answer that lacks another of the app's items proves nothing")
    func partialAnswer() {
        #expect(DoubledItems.doubtful(saved: Self.saved, fresh: Set(Self.readouts.dropLast())).isEmpty)
        #expect(DoubledItems.doubtful(saved: Self.saved, fresh: []).isEmpty)
    }

    @Test("An incomplete answer in between starts the wait over")
    func partialAnswerBetween() {
        var items = DoubledItems()
        let start = ContinuousClock.now
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start)
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts.dropLast()), now: start + .seconds(3))
        let after = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(6))
        #expect(after.isEmpty)
    }

    @Test("Field: a copy listed for a moment while its app is switched on goes in the same session")
    func listedForAMoment() {
        var items = DoubledItems()
        let start = ContinuousClock.now
        let switchingOn = Set(["sensors", "sensors:1", "cpu", "network"].map(Self.istat))
        _ = items.confirmed(saved: Self.readouts, fresh: switchingOn, now: start)
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .milliseconds(350))
        let after = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(6))
        #expect(after == [Self.copy])
    }

    @Test("A second item listed for some seconds is real, however long it stays away")
    func realTwin() {
        var items = DoubledItems()
        let start = ContinuousClock.now
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts + [Self.copy]), now: start)
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts + [Self.copy]), now: start + .seconds(5))
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(6))
        let after = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(60))
        #expect(after.isEmpty)
    }

    @Test("An answer from other apps in between keeps the wait running")
    func otherAppsAnswer() {
        var items = DoubledItems()
        let start = ContinuousClock.now
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start)
        _ = items.confirmed(saved: Self.saved, fresh: ["com.1password.1password:Item-0"], now: start + .seconds(3))
        let after = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(6))
        #expect(after == [Self.copy])
    }

    @Test("A title that ends in a number is no copy unless the title without it is an item too", arguments: [
        ("com.example.timer:Break 5:30", nil),
        ("com.example.app:Item-1", nil),
        ("com.example.app:Status:0", nil),
        ("com.example.app:Status:2", "com.example.app:Status"),
    ] as [(String, String?)])
    func originals(identifier: String, expected: String?) {
        let original = DoubledItems.original(of: identifier)
        let dropped = DoubledItems.doubtful(saved: [identifier], fresh: ["com.example.app:Other"])
        #expect(dropped.isEmpty)
        if let expected { #expect(original == expected) }
        if identifier.hasSuffix("Item-1") || identifier.hasSuffix(":0") { #expect(original == nil) }
    }

    @Test("A copy seen for a moment, gone, and seen again much later is not real at once")
    func twoShortSightings() {
        var items = DoubledItems()
        let start = ContinuousClock.now
        let both = Set(Self.readouts + [Self.copy])
        _ = items.confirmed(saved: Self.readouts, fresh: both, now: start)
        _ = items.confirmed(saved: Self.readouts, fresh: Set(Self.readouts), now: start + .seconds(1))
        _ = items.confirmed(saved: Self.saved, fresh: both, now: start + .seconds(600))
        _ = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(601))
        let after = items.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(607))
        #expect(after == [Self.copy])
    }

    private static func item(copy: Int, pid: pid_t) -> MenuBarItem {
        let tag = MenuBarItemTag(namespace: .string("com.example.app"), title: "Item-0", instanceIndex: copy)
        return ItemsFixture.item("Item-0", tag: tag, ownerPID: pid, sourcePID: pid, isOnScreen: false)
    }

    @Test("When an app's old process quits after an update, its item is listed once, whichever name it keeps", arguments: [0, 1])
    func processQuits(oldCopy: Int) {
        let names = ["com.example.app:Item-0", "com.example.app:Item-0:1"]
        var items = DoubledItems()
        items.noteOwners([Self.item(copy: oldCopy, pid: 10), Self.item(copy: 1 - oldCopy, pid: 20)])
        #expect(items.noteExit(of: 30).isEmpty)
        #expect(items.noteExit(of: 10) == [names[oldCopy]])
        #expect(items.leftOut == [names[oldCopy]])

        items.noteListed([names[0]])
        #expect(items.leftOut == [names[1]])
        items.noteListed(Set(names))
        #expect(items.leftOut.isEmpty, "the app runs twice again")
        items.noteListed([names[0]])
        #expect(items.leftOut.isEmpty)
    }

    @Test("A process that takes its item away before it quits doesn't cost the other one its name")
    func itemLeavesBeforeProcess() {
        var items = DoubledItems()
        items.noteOwners([Self.item(copy: 0, pid: 10), Self.item(copy: 1, pid: 20)])
        items.noteOwners([Self.item(copy: 0, pid: 20)])
        #expect(items.noteExit(of: 10) == ["com.example.app:Item-0:1"])
    }

    @Test("Names that all went to one process stay listed when the other quits")
    func oneProcessTakesEveryName() {
        var items = DoubledItems()
        items.noteOwners([Self.item(copy: 0, pid: 10), Self.item(copy: 1, pid: 20)])
        items.noteOwners([Self.item(copy: 0, pid: 20), Self.item(copy: 1, pid: 20)])
        #expect(items.noteExit(of: 10).isEmpty)
        #expect(items.leftOut.isEmpty)
    }

    @Test("An item listed long enough keeps its place after another process of its app quits")
    func realTwinOfStayingProcess() {
        let names = ["com.example.app:Item-0", "com.example.app:Item-0:1", "com.example.app:Item-0:2"]
        let start = ContinuousClock.now
        var items = DoubledItems()
        for second in [0, 10, 20] {
            items.noteListed(Set(names))
            _ = items.confirmed(saved: names, fresh: Set(names), now: start + .seconds(second))
        }
        items.noteOwners([Self.item(copy: 0, pid: 20), Self.item(copy: 1, pid: 20), Self.item(copy: 2, pid: 10)])
        #expect(items.noteExit(of: 10) == [names[2]])
        for second in [30, 40, 50] {
            #expect(items.confirmed(saved: names, fresh: [names[0]], now: start + .seconds(second)).isEmpty)
        }
        #expect(items.leftOut == [names[2]])
    }

    @Test("After two of three processes quit, only the name still in use is listed")
    func twoProcessesQuit() {
        let names = ["com.example.app:Item-0", "com.example.app:Item-0:1", "com.example.app:Item-0:2"]
        var items = DoubledItems()
        items.noteOwners([Self.item(copy: 0, pid: 10), Self.item(copy: 1, pid: 20), Self.item(copy: 2, pid: 30)])
        items.noteExit(of: 10)
        items.noteExit(of: 20)
        #expect(items.leftOut == Set(names.prefix(2)))

        items.noteListed([names[0]])
        #expect(items.leftOut == Set(names.suffix(2)))
        items.noteListed([names[1]])
        #expect(items.leftOut == [names[0], names[2]])
    }

    @Test("Two items of one process are both kept when it quits")
    func oneProcessQuits() {
        var items = DoubledItems()
        items.noteOwners([Self.item(copy: 0, pid: 10), Self.item(copy: 1, pid: 10)])
        #expect(items.noteExit(of: 10).isEmpty)
        #expect(items.leftOut.isEmpty)
    }

    @MainActor
    @Test("A copy left out stays so after a relaunch, until its app shows it again")
    func leftOutAcrossLaunches() {
        func readTwice(_ names: RetiredItemNames) {
            let start = ContinuousClock.now
            for seconds in [0, 6] {
                _ = names.doubledItems.confirmed(saved: Self.saved, fresh: Set(Self.readouts), now: start + .seconds(seconds))
            }
        }
        #expect(RetiredItemNames().doubledItems.leftOut.isEmpty)
        readTwice(RetiredItemNames())

        let relaunched = RetiredItemNames()
        #expect(relaunched.doubledItems.leftOut == [Self.copy])
        relaunched.doubledItems.noteListed([Self.copy])
        #expect(RetiredItemNames().doubledItems.leftOut.isEmpty)
    }

    @MainActor
    @Test("A copy its app stops showing keeps its saved place, and is listed again when it comes back")
    func savedPlaceIsKept() {
        let manager = MenuBarItemManager()
        let controller = RecordingSectionController(order: [.visible: Self.saved])
        controller.commitsOrders = true
        manager.host.sectionController = { controller }
        manager.host.isNativeHidingActive = { true }
        func item(_ readout: String, instance: Int = 0) -> MenuBarItem {
            let tag = MenuBarItemTag(namespace: .string("com.bjango.istatmenus.status"), title: "com.bjango.istatmenus.\(readout)", instanceIndex: instance)
            return ItemsFixture.item(readout, tag: tag, x: 0, windowID: 1)
        }
        let once = ["sensors", "memory", "cpu", "network", "weather"].map { item($0) }
        let start = ContinuousClock.now
        manager.noteDoubledItems(fresh: once, now: start)
        manager.noteDoubledItems(fresh: once, now: start + .seconds(6))

        func listed() -> [String] {
            LayoutAbsentItems.absentIdentifiers(
                recorded: [Self.copy], present: manager.retiredItemNames, runningBundleIDs: ["com.bjango.istatmenus.status"]
            )
        }
        #expect(controller.sectionItemOrder[.visible] == Self.saved)
        #expect(controller.identifierOrderCalls.isEmpty)
        #expect(listed().isEmpty)

        manager.noteDoubledItems(fresh: once + [item("sensors", instance: 1)], now: start + .seconds(7))
        #expect(listed() == [Self.copy])
    }
}
