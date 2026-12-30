//
//  RevealRoomPlanTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

private enum Bar {
    static let cpu = "com.bjango.istatmenus.status:com.bjango.istatmenus.cpu"
    static let onePassword = "com.1password.1password:Item-0"
    static let superwhisper = "com.superduper.superwhisper:Item-0"
    static let dropbox = "com.getdropbox.dropbox:Item-0"
    static let wifi = "com.apple.MenuBarAgent:com.apple.menuextra.wifi"
    static let thaw = "com.stonerl.Thaw:Thaw.ControlItem.Visible"
    static let istat = "com.bjango.istatmenus.status"
}

/// A click on a hidden item under Native clears the bar to its right before the item is shown.
@Suite("Reveal room: what a click switches off")
struct RevealRoomPlanTests {
    private let drawn = [Bar.onePassword, Bar.superwhisper, Bar.dropbox, Bar.wifi, Bar.thaw]

    @Test("No clear room: every app Thaw may hide goes, never Apple's or Thaw's")
    func clearsEveryHideableApp() {
        let off = RevealRoomPlan.switchedOff(drawnVisible: drawn, clickedApp: Bar.istat, concealed: [], room: .init(need: 174, free: 150.5, arrowUp: false))
        #expect(off == [Bar.onePassword, Bar.superwhisper, Bar.dropbox])
    }

    @Test("Reveal clears every Visible sibling of a selected app, but leaves other absent apps alone")
    func clearsMissingSiblings() {
        let sibling = "com.example.multi:Sibling"
        let drawnMember = "com.example.multi:Drawn"
        let unrelated = "com.example.other:Missing"
        let off = RevealRoomPlan.switchedOff(
            drawnVisible: [drawnMember], authoredVisible: [drawnMember, sibling, unrelated, Bar.cpu],
            clickedApp: Bar.istat, concealed: [], room: .init(need: 30, free: 0, arrowUp: true)
        )
        #expect(off == [drawnMember, sibling])
    }

    @Test("Ample room leaves the bar alone")
    func ampleRoomChangesNothing() {
        #expect(RevealRoomPlan.switchedOff(drawnVisible: drawn, clickedApp: Bar.istat, concealed: [], room: .init(need: 60, free: 300, arrowUp: false)).isEmpty)
    }

    @Test("The arrow up means no room, whatever the reading")
    func arrowUpClears() {
        let off = RevealRoomPlan.switchedOff(drawnVisible: drawn, clickedApp: Bar.istat, concealed: [], room: .init(need: 20, free: 500, arrowUp: true))
        #expect(off == [Bar.onePassword, Bar.superwhisper, Bar.dropbox])
    }

    @Test("The clicked app's own items and items already concealed are not switched off")
    func skipsClickedAndConcealed() {
        let off = RevealRoomPlan.switchedOff(
            drawnVisible: drawn + [Bar.cpu], clickedApp: Bar.istat, concealed: [Bar.dropbox], room: .init(need: 174, free: 0, arrowUp: false)
        )
        #expect(off == [Bar.onePassword, Bar.superwhisper])
    }
}
