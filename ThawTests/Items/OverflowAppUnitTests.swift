//
//  OverflowAppUnitTests.swift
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
    static let memory = "com.bjango.istatmenus.status:com.bjango.istatmenus.memory"
    static let onePassword = "com.1password.1password:Item-0"
    static let dropbox = "com.getdropbox.dropbox:Item-0"
    static let wifi = "com.apple.MenuBarAgent:com.apple.menuextra.wifi"
}

/// Under Native an app is switched on and off whole, so overflow plans it as one unit.
@Suite("Overflow binds each app into one unit")
struct OverflowAppUnitTests {
    @Test("Ungrouped iStat readouts become one unit")
    func ungroupedAppBound() {
        let set = MenuBarItemGroupPolicy.GroupSet(groups: []).bindingApps(in: [Bar.cpu, Bar.onePassword, Bar.sensors, Bar.memory])
        #expect(set.groups.count == 1)
        #expect(Set(set.groups[0]) == [Bar.cpu, Bar.sensors, Bar.memory])
    }

    @Test("Single-item apps and Apple's items are not bound")
    func singlesAndAppleLeftAlone() {
        let wifi2 = "com.apple.MenuBarAgent:com.apple.menuextra.battery"
        let set = MenuBarItemGroupPolicy.GroupSet(groups: []).bindingApps(in: [Bar.onePassword, Bar.wifi, wifi2, Bar.dropbox])
        #expect(set.groups.isEmpty)
    }

    @Test("An existing group holding part of the app absorbs the rest")
    func mergesIntoExistingGroup() {
        let set = MenuBarItemGroupPolicy.GroupSet(groups: [[Bar.cpu, Bar.sensors]]).bindingApps(in: [Bar.cpu, Bar.sensors, Bar.memory])
        #expect(set.groups.count == 1)
        #expect(Set(set.groups[0]) == [Bar.cpu, Bar.sensors, Bar.memory])
    }

    @Test("A user group spanning two apps keeps both and gains the app's missing items")
    func mixedUserGroupGrows() {
        let set = MenuBarItemGroupPolicy.GroupSet(groups: [[Bar.cpu, Bar.onePassword]]).bindingApps(in: [Bar.cpu, Bar.onePassword, Bar.memory])
        #expect(set.groups.count == 1)
        #expect(Set(set.groups[0]) == [Bar.cpu, Bar.onePassword, Bar.memory])
    }

    @Test("Apps that share one switch are one unit")
    func sharedSwitchBinds() {
        let set = MenuBarItemGroupPolicy.GroupSet(groups: []).bindingApps(
            in: ["com.example.one:a", "com.example.one.helper:b", "com.example.two:c"],
            switches: ["com.example.one": "com.example.one", "com.example.one.helper": "com.example.one"]
        )
        #expect(set.groups == [["com.example.one:a", "com.example.one.helper:b"]])
    }
}
