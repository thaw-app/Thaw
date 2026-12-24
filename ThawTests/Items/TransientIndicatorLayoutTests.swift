//
//  TransientIndicatorLayoutTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// Live Activities and camera or microphone pills, as MenuBarAgent tagged them in the field.
@MainActor
@Suite("Live Activities and recording pills on the Layout sheet")
struct TransientIndicatorLayoutTests {
    private static func agentItem(_ title: String, x: CGFloat, windowID: CGWindowID) -> MenuBarItem {
        ItemsFixture.item(title, tag: MenuBarItemTag(namespace: .menuBarAgent, title: title), x: x, width: 64.5, windowID: windowID)
    }

    private let timer = agentItem("live-activity-pill-com.apple.ClockAngel", x: 990.5, windowID: 1)
    private let chrono = agentItem("live-activity-pill-com.apple.chrono.WidgetRenderer-Activities", x: 1060, windowID: 2)
    private let camera = agentItem("av-module-pill-7E57AEA0-BD99-4C0F-B332-2C6156E2978E", x: 1130, windowID: 3)
    private let onePassword = ItemsFixture.item("Item-0", bundle: "com.1password.1password", x: 1150, width: 20, windowID: 4)
    private let wifi = agentItem("com.apple.menuextra.wifi", x: 1425, windowID: 5)

    @Test("The sheet leaves out Live Activities and recording pills, and keeps everything else")
    func sheetLeavesOutTransientIndicators() {
        #expect(!LayoutDisplayedItems.isArrangeable(timer))
        #expect(!LayoutDisplayedItems.isArrangeable(chrono))
        #expect(!LayoutDisplayedItems.isArrangeable(camera))
        #expect(LayoutDisplayedItems.isArrangeable(onePassword))
        #expect(LayoutDisplayedItems.isArrangeable(wifi))
    }

    @Test("Pills stay out of the saved Visible order, and old pill entries are not carried")
    func pillsStayOutOfSavedOrder() {
        let manager = MenuBarItemManager()
        manager.itemCache[.visible] = [timer, chrono, camera, onePassword, wifi]
        let stalePill = "com.apple.MenuBarAgent:av-module-pill-BF9B7D10-B44C-41BB-AFC1-E2C1E4D719A8"
        manager.savedSectionOrder = [
            MenuBarSectionName.visible.rawValue: [stalePill, timer.uniqueIdentifier, onePassword.uniqueIdentifier, wifi.uniqueIdentifier],
        ]
        let order = manager.computeSectionOrder(from: manager.itemCache)[MenuBarSectionName.visible.rawValue] ?? []
        #expect(order.contains(onePassword.uniqueIdentifier))
        #expect(!order.contains(timer.uniqueIdentifier))
        #expect(!order.contains(chrono.uniqueIdentifier))
        #expect(!order.contains(camera.uniqueIdentifier))
        #expect(!order.contains(stalePill))
    }
}
