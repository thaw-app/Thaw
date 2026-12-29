//
//  SharedSwitchRevealsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Shared switch reveals", .scratchDefaults)
struct SharedSwitchRevealsTests {
    private let controller = RecordingSectionController()
    private let ledger = SharedSwitchReveals()

    @Test("Items of a helper inside the app come along, items of other apps and Apple's don't")
    func companionsLiveInTheSameApp() {
        let main = ItemsFixture.item("Main")
        let helper = ItemsFixture.item("Helper")
        let other = ItemsFixture.item("Other")
        let system = ItemsFixture.item("Wi-Fi", tag: MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.wifi"))
        let paths = ["Main": "/Applications/Main.app", "Helper": "/Applications/Main.app", "Other": "/Applications/Other.app"]
        let everything = [main, helper, other, system]
        func companions(of item: MenuBarItem) -> [MenuBarItem] {
            SharedSwitchReveals.companions(of: item, among: everything) { paths[$0.tag.title] ?? "/Applications/Main.app" }
        }
        #expect(companions(of: main) == [helper])
        #expect(companions(of: helper) == [main])
        #expect(companions(of: other).isEmpty)
        #expect(companions(of: system).isEmpty)
        #expect(SharedSwitchReveals.companions(of: main, among: everything) { _ in nil }.isEmpty)
    }

    @Test("Thaw's widgets and helpers hide by themselves, so none brings another along")
    func thawsOwnItemsShareNoSwitch() {
        let own = ThawMenuBarIdentity.bundleIdentifier
        let card = ItemsFixture.item("Card", tag: MenuBarItemTag(namespace: .string("\(own).module.widgets"), title: "Thaw.Card.cpu"))
        let helper = ItemsFixture.item("Extra", tag: MenuBarItemTag(namespace: .string("\(own).extra.sound"), title: "Extra"))
        for item in [card, helper] {
            #expect(SharedSwitchReveals.companions(of: item, among: [card, helper]) { _ in "/Applications/Thaw.app" }.isEmpty)
        }
    }

    @Test("A nested helper belongs to the app that contains it", arguments: [
        ("/Applications/Main.app", "/Applications/Main.app"),
        ("/Applications/Main.app/Contents/Resources/Helper.app", "/Applications/Main.app"),
        ("/usr/local/bin/tool", nil),
    ] as [(String, String?)])
    func outermostApp(path: String, expected: String?) {
        #expect(SharedSwitchReveals.outermostAppPath(containing: URL(filePath: path)) == expected)
    }

    @Test("Each reveal is handed back once, with what it brought along")
    func revealsAreBalanced() {
        controller.revealItemTemporarily("main", alongside: ["helper"], ledger: ledger)
        controller.revealItemTemporarily("main", alongside: [], ledger: ledger)
        #expect(controller.temporaryReveals == ["helper", "main", "main"])

        controller.concealTemporarilyRevealedItemUnlessHeld("main", holds: nil, ledger: ledger)
        #expect(controller.immediateConceals == ["main"])
        controller.scheduleTemporaryItemConcealUnlessHeld("main", holds: nil, ledger: ledger)
        #expect(controller.scheduledConceals == ["main", "helper"])
        controller.concealTemporarilyRevealedItemUnlessHeld("main", holds: nil, ledger: ledger)
        #expect(controller.immediateConceals == ["main", "main"])
    }

    @Test("A companion another app holds shown stays shown")
    func heldCompanionStays() {
        let holds = HeldItemReveals(reveal: { _ in }, conceal: { _ in }, noteHold: { _, _ in })
        holds.hold("helper", for: "module")
        controller.revealItemTemporarily("main", alongside: ["helper"], ledger: ledger)
        controller.concealTemporarilyRevealedItemUnlessHeld("main", holds: holds, ledger: ledger)
        #expect(controller.immediateConceals == ["main"])
    }

    /// Reveals minus conceals of each item, which is how the kit decides what stays shown.
    private var stillShown: [String: Int] {
        var counts = [String: Int]()
        for identifier in controller.temporaryReveals {
            counts[identifier, default: 0] += 1
        }
        for identifier in controller.immediateConceals {
            counts[identifier, default: 0] -= 1
        }
        return counts.filter { $0.value != 0 }
    }

    @Test("A click's reveal that a hold kept shown is handed back at the release, with its companions")
    func releaseHandsBackKeptReveals() {
        let holds = HeldItemReveals(
            reveal: { _ in }, conceal: { [controller, ledger] in controller.concealReleasedItem($0, ledger: ledger) }, noteHold: { _, _ in }
        )
        holds.hold("main", for: "module")
        holds.hold("helper", for: "module")
        controller.revealItemTemporarily("main", alongside: ["helper"], ledger: ledger)
        controller.scheduleTemporaryItemConcealUnlessHeld("main", holds: holds, ledger: ledger)
        #expect(controller.scheduledConceals.isEmpty)

        controller.revealItemTemporarily("other", alongside: ["helper"], ledger: ledger)
        controller.concealTemporarilyRevealedItemUnlessHeld("other", holds: holds, ledger: ledger)
        #expect(stillShown == ["main": 1, "helper": 2])

        holds.releaseAll(for: "module")
        #expect(stillShown.isEmpty)
    }

    @Test("A held item brings its helper, and one release balances every hold but not a click still open")
    func holdBringsTheHelper() {
        let main = ItemsFixture.item("HeldMain"), helper = ItemsFixture.item("HeldHelper")
        let manager = nativeManager(hidden: [main, helper])
        let holds = HeldItemReveals(
            reveal: { [controller] in manager.revealForHold($0, controller: controller) },
            conceal: { [controller] in controller.concealReleasedItem($0) }, noteHold: { _, _ in }
        )
        holds.hold(main.uniqueIdentifier, for: "one")
        holds.hold(main.uniqueIdentifier, for: "two")
        #expect(stillShown == [main.uniqueIdentifier: 2, helper.uniqueIdentifier: 2])

        manager.revealTemporarily(main.uniqueIdentifier, controller: controller)
        holds.releaseAll(for: "one")
        holds.releaseAll(for: "two")
        #expect(stillShown == [main.uniqueIdentifier: 1, helper.uniqueIdentifier: 1])
        controller.concealTemporarilyRevealedItemUnlessHeld(main.uniqueIdentifier, holds: holds)
        #expect(stillShown.isEmpty)
    }

    @Test("An item from before its app relaunched is found by the app's name")
    func relaunchedAppIsFound() throws {
        let bundleID = try #require(Bundle.main.bundleIdentifier)
        let item = ItemsFixture.item("Item-0", bundle: bundleID, ownerPID: 999_999, sourcePID: 999_999)
        let running = try #require(NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first?.bundleURL)
        #expect(SharedSwitchReveals.outermostAppPath(of: item) == SharedSwitchReveals.outermostAppPath(containing: running))
    }

    private func nativeManager(hidden: [MenuBarItem], visible: [MenuBarItem] = []) -> MenuBarItemManager {
        let manager = MenuBarItemManager()
        manager.itemCache[.hidden] = hidden
        manager.itemCache[.visible] = visible
        controller.itemSections = Dictionary(uniqueKeysWithValues:
            hidden.map { ($0.uniqueIdentifier, .hidden) } + visible.map { ($0.uniqueIdentifier, .visible) })
        manager.host.sectionController = { [controller] in controller }
        manager.host.isNativeHidingActive = { true }
        manager.host.appPath = { $0.tag.title == "Other" ? "/Applications/Other.app" : "/Applications/Main.app" }
        return manager
    }

    @Test("Of two running copies the item's own gives the app path, and a copy stands in for a process that is gone")
    func ownCopyGivesThePath() {
        #expect(SharedSwitchReveals.appProcess(of: 42, among: [41, 42]) == 42)
        #expect(SharedSwitchReveals.appProcess(of: 7, among: [41, 42]) == 41)
        #expect(SharedSwitchReveals.appProcess(of: 7, among: []) == 7)
    }

    @Test("Moving an item to Visible takes its helper's item along, so the switch turns on")
    func helperFollowsTheMove() {
        let main = ItemsFixture.item("Main"), helper = ItemsFixture.item("Helper"), other = ItemsFixture.item("Other")
        let manager = nativeManager(hidden: [main, helper, other])
        manager.commitKeepingAppsTogether([main], to: .visible) { controller.itemSections[main.uniqueIdentifier] = .visible }
        #expect(controller.sectionAssignments.map(\.1) == [helper.uniqueIdentifier])
        #expect(controller.sectionAssignments.allSatisfy { $0.0 == .visible })
    }

    @Test("A helper that moves with its app brings its own undrawn items")
    func helperBringsItsUndrawnItems() {
        let main = ItemsFixture.item("Main"), helper = ItemsFixture.item("Helper")
        let undrawn = "\(helper.tag.namespace):Undrawn"
        let manager = nativeManager(hidden: [main, helper])
        controller.sectionItemOrder = [.hidden: [undrawn]]
        controller.sectionsByIdentifier[undrawn] = .hidden
        manager.commitKeepingAppsTogether([main], to: .visible) { controller.itemSections[main.uniqueIdentifier] = .visible }
        #expect(controller.identifierAssignments.map(\.1) == [undrawn])
        #expect(controller.identifierAssignments.map(\.0) == [.visible])
    }

    @Test("Undoing a group's move takes the helper's item back too")
    func helperFollowsTheGroupUndo() {
        let world = LayoutEditorWorld()
        let pair = LayoutEditorWorld.pair(), helper = LayoutEditorWorld.item("Helper")
        world.seat(pair)
        world.seat([helper], in: .hidden)
        controller.itemSections = [helper.uniqueIdentifier: .hidden]
        for member in pair {
            controller.itemSections[member.uniqueIdentifier] = .visible
        }
        world.appState.itemManager.host.sectionController = { [controller] in controller }
        world.appState.itemManager.host.isNativeHidingActive = { true }
        world.appState.itemManager.host.appPath = { _ in "/Applications/Main.app" }
        LayoutSectionMoveUndo.registerGroupUndo(of: pair, from: .visible, to: .hidden, appState: world.appState)
        world.appState.layoutUndo.undo()
        #expect(controller.sectionAssignments.map(\.1) == [helper.uniqueIdentifier])
        #expect(controller.sectionAssignments.map(\.0) == [.visible])
    }

    @Test("A move that was refused leaves the helper where it is")
    func refusedMoveKeepsTheHelper() {
        let main = ItemsFixture.item("Main"), helper = ItemsFixture.item("Helper")
        nativeManager(hidden: [main, helper]).commitKeepingAppsTogether([main], to: .visible) {}
        #expect(controller.sectionAssignments.isEmpty)
    }

    @Test("A click's reveal brings the hidden helper, and its open menu keeps both shown")
    func revealBringsTheHelper() {
        let main = ItemsFixture.item("Main", sourcePID: 11), helper = ItemsFixture.item("Helper", sourcePID: 22)
        let manager = nativeManager(hidden: [main, helper])
        manager.revealTemporarily(main.uniqueIdentifier, controller: controller)
        #expect(controller.temporaryReveals == [helper.uniqueIdentifier, main.uniqueIdentifier])
        #expect(manager.menuPIDs(keepingShown: main).isSuperset(of: [11, 22]))
        controller.concealTemporarilyRevealedItemUnlessHeld(main.uniqueIdentifier, holds: nil)
        #expect(controller.immediateConceals == [main.uniqueIdentifier, helper.uniqueIdentifier])
    }

    @Test("The log says why a revealed item gave no picture")
    func missReasons() {
        let item = ItemsFixture.item("Item-0", bundle: "com.example.alpha")
        let renamed = ItemsFixture.item("Alpha", bundle: "com.example.alpha")
        let other = ItemsFixture.item("Beta")
        #expect(RevealCaptureSession.missReason(for: item, wasMoving: true, lastRead: [item]) == "still moving")
        #expect(RevealCaptureSession.missReason(for: item, wasMoving: false, lastRead: nil) == "the bar was never read")
        #expect(RevealCaptureSession.missReason(for: item, wasMoving: false, lastRead: [other]) == "its app had nothing on the bar")
        #expect(RevealCaptureSession.missReason(for: item, wasMoving: false, lastRead: [other, renamed]).contains("Alpha"))
    }
}
