//
//  CustomMenuBarItemTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Testing
@testable import Thaw

@Suite("The user's own menu bar items")
struct CustomMenuBarItemTests {
    private static let mail = CustomItemAction(kind: .app, target: "com.apple.mail", path: "/System/Applications/Mail.app")
    private static let notes = CustomItemAction(kind: .file, target: "/Users/me/Notes.txt", title: "Notes")
    private static let unfinished = CustomItemAction(kind: .link, target: "not a link")
    private static let docs = CustomItemAction(kind: .link, target: "https://example.com/docs")

    private func item(_ click: CustomMenuBarItem.Click, _ actions: [CustomItemAction]) -> CustomMenuBarItem {
        CustomMenuBarItem(slot: 1, name: "Work", click: click, actions: actions)
    }

    @Test("Reads the stored list: missing fields take defaults, and an unreadable action or item is dropped")
    func decodesStoredList() throws {
        let json = """
        [
          {"id": "6F9B1D6E-0D8A-4D2B-9C55-2E8C9D3F7A10", "slot": 2, "name": "Work",
           "icon": {"symbol": "briefcase", "color": "#FF0000"}, "usesAppIcon": true, "click": "menu",
           "actions": [
             {"id": "0B1F7C36-4E3A-4E8B-8D1D-6F1F5C9A2B33", "kind": "app", "target": "com.apple.mail",
              "path": "/System/Applications/Mail.app", "title": "Mail"},
             {"kind": "script", "target": "/tmp/run.sh"},
             {"kind": "shortcut", "target": "Log Water"}
           ]},
          {"id": "8C2D7A51-3F1E-4B6A-A9C4-7D5E2F1B0C99", "slot": 3},
          {"slot": 4, "name": "No id"},
          {"id": "1A2B3C4D-5E6F-4A1B-8C2D-3E4F5A6B7C8D", "slot": 9, "name": "Out of range"},
          {"id": "2B3C4D5E-6F70-4B2C-9D3E-4F5A6B7C8D9E", "slot": 2, "name": "Slot taken"},
          {"id": "3C4D5E6F-7081-4C3D-AE4F-5A6B7C8D9EAF", "slot": 1, "click": "someday"}
        ]
        """
        let items = try CustomMenuBarItem.decodeList(Data(json.utf8))

        #expect(items.map(\.slot) == [2, 3, 1])
        let work = items[0]
        #expect(work.name == "Work")
        #expect(work.icon == ["symbol": "briefcase", "color": "#FF0000"])
        #expect(work.usesAppIcon)
        #expect(work.click == .showMenu)
        #expect(work.actions.map(\.kind) == [.app, .shortcut], "an action this build can't read is left out")
        #expect(work.actions[0].path == "/System/Applications/Mail.app")
        #expect(work.actions[1].title.isEmpty)

        let bare = items[1]
        #expect(bare.name.isEmpty && bare.actions.isEmpty && !bare.usesAppIcon)
        #expect(bare.showsAppBadge, "items saved before the badge switch show the badge")
        #expect(bare.icon == ["symbol": CustomMenuBarItem.defaultSymbol])
        #expect(bare.click == .runAction)
        #expect(items[2].click == .runAction, "a click this build doesn't know runs the action")
    }

    @Test("What is written reads back the same")
    func roundTrip() throws {
        let original = [item(.showMenu, [Self.mail, Self.notes, Self.docs])]
        let decoded = try CustomMenuBarItem.decodeList(JSONEncoder().encode(original))
        #expect(decoded == original)
    }

    @Test("The helper gets the name, and the menu's entries only when a click opens a menu")
    func helperDescription() {
        let single = item(.runAction, [Self.mail, Self.notes])
        #expect(single.helperDescription(isTemplate: true) == CustomItemDescription(name: "Work", isTemplate: true, menu: nil))

        let menu = item(.showMenu, [Self.mail, Self.unfinished, Self.notes, Self.docs])
        #expect(menu.helperDescription(isTemplate: false).menu == ["Mail", "Notes", "https://example.com/docs"])
        #expect(menu.helperDescription(isTemplate: false).isTemplate == false)
    }

    @Test("An entry without a title is named after what it opens")
    func menuTitles() {
        #expect(CustomItemAction(kind: .app, target: "com.example.app").menuTitle == "com.example.app")
        #expect(CustomItemAction(kind: .file, target: "/Users/me/Projects").menuTitle == "Projects")
        #expect(CustomItemAction(kind: .shortcut, target: " Log Water ").menuTitle == "Log Water")
        #expect(CustomItemAction(kind: .link, target: "x", title: "  Docs ").menuTitle == "Docs")
    }

    @Test("Only finished actions run: an app needs a bundle or a path, a link a scheme")
    func completeness() {
        #expect(CustomItemAction(kind: .app, path: "/Applications/Tool.app").isComplete)
        #expect(!CustomItemAction(kind: .app).isComplete)
        #expect(!CustomItemAction(kind: .file, target: "  ").isComplete)
        #expect(!Self.unfinished.isComplete)
        #expect(CustomItemAction(kind: .link, target: "example-app://add?title=Milk").isComplete)
    }

    @Test("A click runs the one action settings show, and a menu entry runs its own")
    func routing() {
        #expect(item(.runAction, [Self.notes, Self.mail]).action(forEntry: nil) == Self.notes)
        #expect(
            item(.runAction, [Self.unfinished, Self.notes]).action(forEntry: nil) == nil,
            "actions left from a menu stay hidden and never run"
        )
        #expect(item(.runAction, [Self.docs, Self.mail]).appAction == nil, "nor give the item their icon")

        let menu = item(.showMenu, [Self.mail, Self.unfinished, Self.notes])
        #expect(menu.action(forEntry: 0) == Self.mail)
        #expect(menu.action(forEntry: 1) == Self.notes, "the index counts the entries the menu shows")
    }

    @Test("A request that doesn't match what the item shows runs nothing", arguments: [
        (CustomMenuBarItem.Click.runAction, 0),
        (.showMenu, -1),
        (.showMenu, 2),
        (.showMenu, Int.max),
    ])
    func unknownEntries(click: CustomMenuBarItem.Click, entry: Int) {
        #expect(item(click, [Self.mail, Self.notes]).action(forEntry: entry) == nil)
    }

    @Test("A click on an item with a menu, or on one with nothing finished, runs nothing")
    func nothingToRun() {
        #expect(item(.showMenu, [Self.mail]).action(forEntry: nil) == nil)
        #expect(item(.runAction, [Self.unfinished]).action(forEntry: nil) == nil)
    }

    @Test("A request is read as numbers only, and anything else is refused")
    func requests() {
        #expect(CustomItemRequest(userInfo: ["item": 2]) == CustomItemRequest(item: 2, entry: nil))
        #expect(CustomItemRequest(userInfo: ["item": 1, "entry": 3]) == CustomItemRequest(item: 1, entry: 3))
        #expect(CustomItemRequest(userInfo: ["item": 1, "entry": "3"]) == nil)
        #expect(CustomItemRequest(userInfo: ["item": "1"]) == nil)
        #expect(CustomItemRequest(userInfo: ["url": "file:///tmp"]) == nil)
        #expect(CustomItemRequest(userInfo: nil) == nil)
    }
}

@Suite("Custom item slots")
struct CustomItemSlotTests {
    private static let thaw = ThawMenuBarIdentity.bundleIdentifier

    @Test("Each slot is its own bundle, with the autosave name the helper gives its item")
    func identity() throws {
        #expect(CustomItemSlot.all.map(\.number) == [1, 2, 3, 4])
        let slot = try #require(CustomItemSlot(number: 3))
        #expect(slot.bundleIdentifier == "\(Self.thaw).extra.custom3")
        #expect(slot.itemIdentifier == "\(Self.thaw).extra.custom3:Thaw.Extra.Custom3")
        #expect(slot.bundleURL.lastPathComponent == "Thaw Item 3.app")
        #expect(slot.updateNotification.rawValue == "\(Self.thaw).extra.custom3.update")
        #expect(CustomItemSlot.chosenNotification.rawValue == "\(Self.thaw).extra.custom.chosen")
        #expect(CustomItemSlot(bundleIdentifier: slot.bundleIdentifier) == slot)
    }

    @Test("Other bundles, stand-ins and numbers out of range are not slots")
    func notSlots() {
        for bundle in ["\(Self.thaw).extra.custom0", "\(Self.thaw).extra.custom5", "\(Self.thaw).extra.customX",
                       "\(Self.thaw).extra.slot1", "\(Self.thaw).extra.focus", "com.example.app"]
        {
            #expect(!CustomItemSlot.owns(bundleIdentifier: bundle), "\(bundle)")
        }
        #expect(!CustomItemSlot.owns(bundleIdentifier: nil))
        #expect(!SystemExtraStandIn.owns(bundleIdentifier: "\(Self.thaw).extra.custom1"), "the user's items are not stand-ins")
        #expect(CustomItemSlot(number: 0) == nil)
    }
}
