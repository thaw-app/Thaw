//
//  LayoutVisibleRowOrderTests.swift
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
    static let superwhisper = "com.superduper.superwhisper:Item-0"
    static let dropbox = "com.getdropbox.dropbox:Item-0"
    static let thaw = "com.stonerl.Thaw:Thaw.ControlItem.Visible"
}

/// Field 02:55: overflow switched iStat off, the cache filed its items after the drawn ones, and the
/// Visible row read 1Password ... AlDente, then iStat. The row must follow the saved order.
@Suite("Layout's Visible row follows the saved order")
struct LayoutVisibleRowOrderTests {
    @Test("iStat appended by the cache is put back before 1Password")
    func overflowedAppKeepsItsSlot() throws {
        let saved = [Bar.thaw, Bar.cpu, Bar.sensors, Bar.memory, Bar.onePassword, Bar.superwhisper, Bar.dropbox]
        let cacheOrder = [Bar.thaw, Bar.onePassword, Bar.superwhisper, Bar.dropbox, Bar.memory, Bar.cpu, Bar.sensors]
        let items = try cacheOrder.map { try #require(LayoutAbsentItems.standIn(for: $0)) }
        let listed = LayoutDisplayedItems.authoredOrdered(items, own: saved, visible: saved)
        #expect(listed.map(\.uniqueIdentifier) == saved)
    }

    @Test("An item saved after the Clock is listed before Control Center and the Clock", .scratchDefaults)
    @MainActor
    func fixedItemsStayLast() {
        let world = LayoutEditorWorld()
        let app = LayoutEditorWorld.item("App"), helper = LayoutEditorWorld.item("Helper")
        let fixed = ["com.apple.menuextra.controlcenter", "com.apple.menuextra.clock"].map {
            LayoutEditorWorld.item(MenuBarItemTag(namespace: .menuBarAgent, title: $0))
        }
        let saved = [app] + fixed + [helper]
        let controller = RecordingSectionController(order: [.visible: saved.map(\.uniqueIdentifier)])
        world.appState.menuBarManager.sectionController = controller
        world.appState.itemManager.host.isNativeHidingActive = { true }
        var inventory = MenuBarItemCache(displayID: 1)
        inventory[.visible] = saved

        let listed = LayoutDisplayedItems.items(in: .visible, from: inventory, appState: world.appState, replacedOriginals: [])
        #expect(listed.map(\.uniqueIdentifier) == ([app, helper] + fixed).map(\.uniqueIdentifier))
    }
}
