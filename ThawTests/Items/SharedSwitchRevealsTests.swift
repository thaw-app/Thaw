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
@Suite("Shared switch reveals")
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

    @Test("Moving an item to Visible takes its helper's item along, so the switch turns on")
    func helperFollowsTheMove() {
        let main = ItemsFixture.item("Main"), helper = ItemsFixture.item("Helper"), other = ItemsFixture.item("Other")
        let manager = nativeManager(hidden: [main, helper, other])
        manager.commitKeepingAppsTogether([main], to: .visible) { controller.itemSections[main.uniqueIdentifier] = .visible }
        #expect(controller.sectionAssignments.map(\.1) == [helper.uniqueIdentifier])
        #expect(controller.sectionAssignments.allSatisfy { $0.0 == .visible })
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
        #expect(RevealCaptureSession.missReason(for: item, wasMoving: false, lastRead: [other]) == "its app had nothing on the bar")
        #expect(RevealCaptureSession.missReason(for: item, wasMoving: false, lastRead: [other, renamed]).contains("Alpha"))
    }
}
