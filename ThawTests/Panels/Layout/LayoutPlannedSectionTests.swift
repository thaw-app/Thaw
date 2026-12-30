//
//  LayoutPlannedSectionTests.swift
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
    static let thaw = "com.stonerl.Thaw:Thaw.ControlItem.Visible"
}

/// Under Native, Layout lists each item in the section the saved order puts it in.
@Suite("Layout lists the planned section")
struct LayoutPlannedSectionTests {
    private let saved = LayoutDisplayedItems.savedSections([
        .visible: [Bar.thaw, Bar.cpu, Bar.sensors, Bar.memory, Bar.onePassword],
        .hidden: ["org.cryptomator:Item-0"],
    ])

    @Test("iStat switched off by overflow is still Visible in Layout")
    func overflowedStaysVisible() {
        for item in [Bar.cpu, Bar.sensors, Bar.memory] {
            #expect(LayoutDisplayedItems.plannedSection(of: item, saved: saved, assigned: .hidden) == .visible)
        }
    }

    @Test("A Hidden item stays Hidden")
    func hiddenStaysHidden() {
        #expect(LayoutDisplayedItems.plannedSection(of: "org.cryptomator:Item-0", saved: saved, assigned: .visible) == .hidden)
    }

    @Test("An item the saved order does not name falls back to its assignment")
    func unnamedFallsBack() {
        #expect(LayoutDisplayedItems.plannedSection(of: Bar.dropbox, saved: saved, assigned: .alwaysHidden) == .alwaysHidden)
    }

    @Test("A second instance is its own item: it follows the saved order only where named")
    func secondInstanceIsDistinct() {
        #expect(LayoutDisplayedItems.plannedSection(of: Bar.cpu + ":1", saved: saved, assigned: .hidden) == .hidden)
    }

    @Test("An item saved in two sections is listed in the first of them")
    func savedTwice() {
        let saved = LayoutDisplayedItems.savedSections([.hidden: [Bar.dropbox], .visible: [Bar.dropbox]])
        #expect(LayoutDisplayedItems.plannedSection(of: Bar.dropbox, saved: saved, assigned: .alwaysHidden) == .visible)
    }

    @Test("With Always Hidden off its items are listed in Hidden")
    func alwaysHiddenOff() {
        let saved = LayoutDisplayedItems.savedSections([.alwaysHidden: [Bar.dropbox]])
        #expect(LayoutDisplayedItems.plannedSection(of: Bar.dropbox, saved: saved, assigned: .hidden, allowsAlwaysHidden: false) == .hidden)
    }
}
