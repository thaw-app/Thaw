//
//  HiddenWhenFullTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Observation
import os
import Testing
@testable import Thaw

@Suite("Apps that leave while the menu bar is full", .serialized, .scratchDefaults)
struct HiddenWhenFullTests {
    private let istat = ["com.bjango.istatmenus.status:cpu", "com.bjango.istatmenus.status:memory"]
    private let dropbox = "com.getdropbox.dropbox:Item-0"
    private var lane: [String] { [dropbox] + istat }

    @Test("A chosen app goes whole as soon as anything has to go, and stays while everything fits")
    func goesFirst() {
        let apps: Set = ["com.bjango.istatmenus.status"]
        let gone = HiddenWhenFull.firstToGo(lane: lane, apps: apps, planned: [dropbox], groups: .empty)
        #expect(gone == Set(istat))
        #expect(HiddenWhenFull.firstToGo(lane: lane, apps: apps, planned: [], groups: .empty).isEmpty)
        #expect(HiddenWhenFull.firstToGo(lane: lane, apps: [], planned: [dropbox], groups: .empty).isEmpty)
    }

    @Test("The rest of its group goes with it")
    func takesItsGroup() {
        let groups = MenuBarItemGroupPolicy.GroupSet(groups: [[istat[0], dropbox]])
        let gone = HiddenWhenFull.firstToGo(lane: lane, apps: ["com.getdropbox.dropbox"], planned: [istat[1]], groups: groups)
        #expect(gone == [istat[0], dropbox])
    }

    /// Field 04:43: iStat Menus was chosen from the open Thaw Bar, which kept listing it until it was reopened.
    @MainActor
    @Test("Choosing an app has whatever lists the chosen apps draw again")
    func redrawsOpenLists() {
        let changes = OSAllocatedUnfairLock(initialState: 0)
        withObservationTracking {
            _ = HiddenWhenFull.apps()
        } onChange: {
            changes.withLock { $0 += 1 }
        }
        HiddenWhenFull.set(true, apps: ["com.example.chosen"])
        #expect(changes.withLock { $0 } == 1)
        #expect(HiddenWhenFull.apps() == ["com.example.chosen"])
        HiddenWhenFull.set(false, apps: ["com.example.chosen"])
        #expect(HiddenWhenFull.apps().isEmpty)
    }

    @MainActor
    @Test("The choice is not offered for an app Native hiding cannot switch off, and stays for the others in its group")
    func notOfferedForUnhideable() {
        let stuck = ItemsFixture.item("Item-0", bundle: "com.example.stuck", x: 0, width: 40, windowID: 1)
        let other = ItemsFixture.item("Item-0", bundle: "com.example.other", x: 40, width: 40, windowID: 2)
        let manager = MenuBarItemManager()
        #expect(HiddenWhenFull.offeredApps(of: [stuck], manager: manager, unhideable: ["com.example.stuck"]).isEmpty)
        #expect(HiddenWhenFull.offeredApps(of: [stuck, other], manager: manager, unhideable: ["com.example.stuck"]) == ["com.example.other"])

        HiddenWhenFull.set(true, apps: ["com.example.stuck"])
        #expect(HiddenWhenFull.offeredApps(of: [stuck], manager: manager, unhideable: ["com.example.stuck"]) == ["com.example.stuck"], "a choice made earlier can be cleared")
    }

    @MainActor
    @Test("The Thaw Bar leaves out a chosen app that overflowed, not one the user hid")
    func thawBarList() {
        let item = ItemsFixture.item("cpu", bundle: "com.bjango.istatmenus.status", x: 0, width: 40, windowID: 1)
        let apps: Set = ["com.bjango.istatmenus.status"]
        #expect(HiddenWhenFull.excluding([item], apps: apps) { _ in true }.isEmpty)
        #expect(HiddenWhenFull.excluding([item], apps: apps) { _ in false }.count == 1)
        #expect(HiddenWhenFull.excluding([item], apps: []) { _ in true }.count == 1)
    }

    @Test("The choice is offered under Native hiding, and works only while overflow runs")
    func entry() {
        #expect(HiddenWhenFull.entry(nativeHiding: true, overflowEnabled: true) == .enabled)
        #expect(HiddenWhenFull.entry(nativeHiding: true, overflowEnabled: false) == .disabled)
        #expect(HiddenWhenFull.entry(nativeHiding: false, overflowEnabled: true) == .absent)
    }
}
