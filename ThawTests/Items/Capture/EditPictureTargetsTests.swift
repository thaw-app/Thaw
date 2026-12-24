//
//  EditPictureTargetsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

private enum Bar {
    static let cpu = "com.bjango.istatmenus.status:com.bjango.istatmenus.cpu"
    static let sensors = "com.bjango.istatmenus.status:com.bjango.istatmenus.sensors"
    static let dropbox = "com.getdropbox.dropbox:Item-0"
    static let wifi = "com.apple.MenuBarAgent:com.apple.menuextra.wifi"
    static let thaw = "com.stonerl.Thaw:Thaw.ControlItem.Visible"
    static let istat = "com.bjango.istatmenus.status"
}

/// The pencil photographs saved Visible items that have no picture, even ones the bar does not list.
@Suite("Edit pictures: which saved items need one")
struct EditPictureTargetsTests {
    private let running: Set<String> = [Bar.istat, "com.1password.1password"]

    @Test("Switched-off iStat readouts without pictures are targets")
    func absentIStatIsTarget() {
        let keys = MenuBarItemImageCache.savedKeysMissingPictures(saved: [Bar.cpu, Bar.sensors], pictured: [], running: running)
        #expect(keys == [Bar.cpu, Bar.sensors])
    }

    @Test("Items with a picture are skipped, so a second press does nothing")
    func picturedSkipped() {
        let keys = MenuBarItemImageCache.savedKeysMissingPictures(saved: [Bar.cpu, Bar.sensors], pictured: [Bar.cpu, Bar.sensors], running: running)
        #expect(keys.isEmpty)
    }

    @Test("Apple's, Thaw's, pills and apps not running are never targets")
    func excluded() {
        let saved = [Bar.wifi, Bar.thaw, "com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel", Bar.dropbox]
        #expect(MenuBarItemImageCache.savedKeysMissingPictures(saved: saved, pictured: [], running: running).isEmpty)
    }
}
