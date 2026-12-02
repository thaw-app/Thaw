//
//  MenuBarItemHoverReadoutsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("What hovering over one menu bar item shows", .serialized, .scratchDefaults)
struct MenuBarItemHoverReadoutsTests {
    private static let item = LayoutEditorWorld.item("Alpha")
    private static var identifier: String {
        item.tag.tagIdentifier
    }

    @Test("Every item is on until it is switched off, and switching it back on forgets it")
    func perItemSwitch() {
        #expect(MenuBarItemHoverReadouts.isOn(for: Self.identifier))
        MenuBarItemHoverReadouts.setOn(false, for: Self.identifier)
        MenuBarItemHoverReadouts.setOn(false, for: "a:A")
        #expect(!MenuBarItemHoverReadouts.isOn(for: Self.identifier))
        #expect(Defaults.store.stringArray(forKey: MenuBarItemHoverReadouts.switchedOffKey) == ["a:A", Self.identifier].sorted())
        MenuBarItemHoverReadouts.setOn(true, for: Self.identifier)
        #expect(MenuBarItemHoverReadouts.switchedOff() == ["a:A"])
    }

    @Test("Resetting Visibility switches every item back on, and each write tells the toggles to read again")
    func resetAndRevision() {
        let before = MenuBarItemSwitchRevision.shared.value
        MenuBarItemHoverReadouts.setOn(false, for: Self.identifier)
        MenuBarItemAlertReveals.setEnabled(false, for: Self.identifier)
        #expect(MenuBarItemSwitchRevision.shared.value == before + 2)
        AppSettings().resetVisibility()
        #expect(MenuBarItemHoverReadouts.isOn(for: Self.identifier))
    }

    @Test("The name stays away from an item switched off and from the item the details hang under")
    func nameYields() {
        defer { MenuBarItemHoverReadouts.detailsItemWindowID = nil }
        #expect(MenuBarItemHoverReadouts.showsName(identifier: Self.identifier, windowID: 7))
        #expect(MenuBarItemHoverReadouts.showsName(identifier: nil, windowID: 7), "Thaw's own icon has no switch")
        MenuBarItemHoverReadouts.detailsItemWindowID = 7
        #expect(!MenuBarItemHoverReadouts.showsName(identifier: Self.identifier, windowID: 7))
        #expect(MenuBarItemHoverReadouts.showsName(identifier: Self.identifier, windowID: 8))
        MenuBarItemHoverReadouts.setOn(false, for: Self.identifier)
        #expect(!MenuBarItemHoverReadouts.showsName(identifier: Self.identifier, windowID: 8))
    }

    @Test("The item's menu carries the switch, checked while it is on, and choosing it flips it")
    func menuEntry() throws {
        let world = LayoutEditorWorld()
        world.seat([Self.item])
        let title = String(localized: "Show Name and Details on Hover")
        func entry() throws -> NSMenuItem {
            let menu = try #require(LayoutBarItemMenu.menu(subject: .item(Self.item), section: .visible, orderedItems: [Self.item], appState: world.appState))
            return try #require(menu.items.first { $0.title == title })
        }
        let on = try entry()
        #expect(on.state == .on)
        _ = on.target?.perform(on.action, with: on)
        #expect(!MenuBarItemHoverReadouts.isOn(for: Self.identifier))
        #expect(try entry().state == .off)
    }
}
