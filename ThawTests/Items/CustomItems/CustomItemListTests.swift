//
//  CustomItemListTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@Suite("The list of your items")
struct CustomItemListTests {
    private typealias Group = CustomItemList.Group

    private let mail = CustomMenuBarItem(name: "Mail")
    private let notes = CustomMenuBarItem(name: "Notes")
    private let docs = CustomMenuBarItem(name: "Docs")

    private func names(_ list: CustomItemList) -> [[String]] {
        list.groups.map { $0.items.map(\.name) }
    }

    private func applying(_ edits: [CustomItemListEdit], to list: CustomItemList) -> CustomItemList {
        var list = list
        edits.forEach { list.apply($0) }
        return list
    }

    @Test("Starts empty, and reads back what was written")
    func roundTrip() throws {
        #expect(CustomItemList().groups.isEmpty)
        let list = applying(
            [.setInMenuBar(notes.id, true), .setPanelIcon(.newPanelIcon())],
            to: CustomItemList(groups: [Group(name: "Work", items: [mail, notes])])
        )
        #expect(list.menuBarItems.map(\.slot) == [1, 2])
        #expect(try JSONDecoder().decode(CustomItemList.self, from: JSONEncoder().encode(list)) == list)
    }

    @Test("A group or an item this build can't read is left out, and a slot is held once")
    func lenientDecoding() throws {
        let json = """
        {"groups": [
          {"id": "6F9B1D6E-0D8A-4D2B-9C55-2E8C9D3F7A10", "items": [
            {"id": "8C2D7A51-3F1E-4B6A-A9C4-7D5E2F1B0C99", "name": "Mail", "slot": 2},
            {"name": "No id"},
            {"id": "8C2D7A51-3F1E-4B6A-A9C4-7D5E2F1B0C99", "name": "Twice"},
            {"id": "0B2D7A51-3F1E-4B6A-A9C4-7D5E2F1B0C99", "name": "Same slot", "slot": 2},
            {"id": "0C2D7A51-3F1E-4B6A-A9C4-7D5E2F1B0C99", "name": "No such slot", "slot": 9}
          ]},
          {"name": "No id"},
          {"id": "1A2B3C4D-5E6F-4A1B-8C2D-3E4F5A6B7C8D", "name": "Empty"}
        ], "panelIcon": {"name": "No id"}}
        """
        let list = try JSONDecoder().decode(CustomItemList.self, from: Data(json.utf8))
        #expect(list.groups.map(\.name) == ["", "Empty"])
        #expect(names(list) == [["Mail", "Same slot", "No such slot"], []])
        #expect(list.items.map(\.slot) == [2, nil, nil] && list.panelIcon == nil)
    }

    @Test("Holds as many items as the user adds, each once, in a group made for the first")
    func unlimitedItems() {
        let group = UUID()
        let items = (1 ... 12).map { CustomMenuBarItem(slot: 1, name: "Item \($0)") }
        let list = applying((items + items.prefix(1)).map { .addItem($0, newGroup: group) }, to: CustomItemList())
        #expect(list.groups.map(\.id) == [group])
        #expect(list.items.map(\.id) == items.map(\.id) && list.menuBarItems.isEmpty)
    }

    @Test("Four of them can be in the menu bar, the panel's icon among them, and leaving frees the slot")
    func slots() {
        let more = CustomMenuBarItem(name: "More")
        let all = [mail, notes, docs, more]
        var list = CustomItemList(groups: [Group(items: all)])
        list.apply(.setPanelIcon(.newPanelIcon()))
        for item in all {
            list.apply(.setInMenuBar(item.id, true))
        }
        #expect(list.panelIcon?.slot == 1 && list.items.map(\.slot) == [2, 3, 4, nil] && list.freeSlot == nil)

        list.apply(.setPanelIcon(nil))
        list.apply(.setInMenuBar(more.id, true))
        #expect(list.item(more.id)?.slot == 1)
        list.apply(.setPanelIcon(.newPanelIcon()))
        #expect(list.panelIcon == nil, "no slot is free")
        list.apply(.setInMenuBar(notes.id, false))
        #expect(list.freeSlot == 3)
        list.apply(.updateItem(mail.withSlot(4)))
        #expect(list.item(mail.id)?.slot == 2, "an edit doesn't change the slot")
    }

    @Test("Items are changed, moved between groups and removed")
    func itemEdits() {
        let work = Group(items: [mail, notes])
        let home = Group(items: [docs])
        var list = CustomItemList(groups: [work, home])
        list.apply(.moveItem(notes.id, to: work.id, before: mail.id))
        #expect(names(list) == [["Notes", "Mail"], ["Docs"]])
        list.apply(.moveItem(mail.id, to: home.id, before: docs.id))
        #expect(names(list) == [["Notes"], ["Mail", "Docs"]])
        var renamed = mail
        renamed.name = "Post"
        list.apply(.updateItem(renamed))
        list.apply(.removeItem(docs.id))
        #expect(names(list) == [["Notes"], ["Post"]])
    }

    @Test("Groups are named and moved, and ungrouping keeps the items")
    func groupEdits() {
        let groups = [Group(name: "A", items: [mail]), Group(name: "B", items: [notes]), Group(name: "C", items: [docs])]
        var list = CustomItemList(groups: groups)
        list.apply(.moveGroup(groups[2].id, before: groups[0].id))
        #expect(list.groups.map(\.name) == ["C", "A", "B"])
        list.apply(.moveGroup(groups[2].id, before: nil))
        list.apply(.renameGroup(groups[1].id, to: "Home"))
        #expect(list.groups.map(\.name) == ["A", "Home", "C"])

        list.apply(.ungroup(groups[1].id))
        #expect(names(list) == [["Mail", "Notes"], ["Docs"]])
        list.apply(.ungroup(groups[0].id))
        #expect(names(list) == [["Mail", "Notes", "Docs"]])
        list.apply(.ungroup(groups[2].id))
        #expect(names(list) == [["Mail", "Notes", "Docs"]] && list.groups[0].name.isEmpty)
    }

    @Test("Each item and group moves one place at a time, and no further than the ends")
    func moves() {
        let groups = [Group(items: [mail, notes, docs]), Group()]
        let list = CustomItemList(groups: groups)
        func after(_ edit: CustomItemListEdit?) -> [[String]]? {
            edit.map { names(applying([$0], to: list)) }
        }
        #expect(list.moves(ofItem: mail.id).up == nil && list.moves(ofItem: docs.id).down == nil)
        #expect(after(list.moves(ofItem: mail.id).down) == [["Notes", "Mail", "Docs"], []])
        #expect(after(list.moves(ofItem: notes.id).down) == [["Mail", "Docs", "Notes"], []])
        #expect(after(list.moves(ofItem: docs.id).up) == [["Mail", "Docs", "Notes"], []])
        #expect(after(list.moves(ofGroup: groups[0].id).down) == [[], ["Mail", "Notes", "Docs"]])
        #expect(list.moves(ofGroup: groups[0].id).up == nil && list.moves(ofItem: UUID()) == .init())
    }

    @Test("A dropped item takes the place of the one it lands on")
    func drops() {
        let other = CustomMenuBarItem(name: "Other")
        let list = CustomItemList(groups: [Group(items: [mail, notes, docs]), Group(items: [other])])
        func after(_ id: UUID, on target: UUID) -> [[String]]? {
            list.drop(id, on: target).map { names(applying([$0], to: list)) }
        }
        #expect(after(mail.id, on: notes.id) == [["Notes", "Mail", "Docs"], ["Other"]])
        #expect(after(mail.id, on: docs.id) == [["Notes", "Docs", "Mail"], ["Other"]])
        #expect(after(docs.id, on: mail.id) == [["Docs", "Mail", "Notes"], ["Other"]])
        #expect(after(other.id, on: notes.id) == [["Mail", "Other", "Notes", "Docs"], []])
        #expect(after(mail.id, on: mail.id) == nil && after(UUID(), on: mail.id) == nil && after(mail.id, on: UUID()) == nil)
    }

    @Test("An edit naming something that is gone, or a move onto itself, changes nothing")
    func staleEdits() {
        let group = Group(items: [mail, notes])
        let list = CustomItemList(groups: [group, Group()])
        let gone = UUID()
        let edits: [CustomItemListEdit] = [
            .addGroup(group), .renameGroup(gone, to: "X"), .ungroup(gone),
            .moveGroup(gone, before: nil), .moveGroup(group.id, before: group.id), .moveGroup(group.id, before: gone),
            .addItem(mail, newGroup: gone), .updateItem(docs), .removeItem(docs.id),
            .moveItem(docs.id, to: group.id, before: nil), .moveItem(mail.id, to: gone, before: nil),
            .moveItem(mail.id, to: group.id, before: mail.id), .moveItem(mail.id, to: group.id, before: gone),
            .setInMenuBar(docs.id, true), .setInMenuBar(mail.id, false), .setPanelIcon(nil),
        ]
        for edit in edits {
            #expect(applying([edit], to: list) == list, "\(edit)")
        }
    }

    @Test("The menu bar's saved list comes first: new items join, changed ones win, and missing ones left the bar")
    func merging() {
        let fresh = CustomItemList().merging(menuBar: [mail.withSlot(1), notes.withSlot(3)])
        #expect(names(fresh) == [["Mail", "Notes"]] && fresh.items.map(\.slot) == [1, 3])
        #expect(fresh.merging(menuBar: fresh.menuBarItems) == fresh)
        #expect(CustomItemList().merging(menuBar: []) == CustomItemList())

        var post = mail.withSlot(2)
        post.name = "Post"
        let merged = CustomItemList(groups: [Group(name: "Work", items: [mail.withSlot(1), notes.withSlot(3)])])
            .merging(menuBar: [post, docs.withSlot(4)])
        #expect(merged.groups.map(\.name) == ["", "Work"])
        #expect(names(merged) == [["Docs"], ["Post", "Notes"]] && merged.items.map(\.slot) == [4, 2, nil])
    }

    @Test("The panel's icon is recognized in the menu bar's list, also after an older build dropped its action")
    func mergingPanelIcon() {
        let icon = CustomMenuBarItem.newPanelIcon().withSlot(2)
        let list = CustomItemList().merging(menuBar: [mail.withSlot(1), icon])
        #expect(list.panelIcon == icon && list.items.map(\.id) == [mail.id])

        var dropped = icon
        dropped.actions = []
        #expect(list.merging(menuBar: [dropped]).panelIcon == icon)
        #expect(list.merging(menuBar: [mail.withSlot(1)]).panelIcon == nil)
    }
}

@Suite("New items")
struct NewCustomItemTests {
    @Test("An app or a file that was picked names its item and gives it an icon")
    func picked() {
        let app = CustomMenuBarItem.opening(URL(filePath: "/System/Applications/Mail.app"), as: .app)
        #expect(app.name == "Mail" && app.usesAppIcon && app.actions.first?.target == "com.apple.mail")
        let file = CustomMenuBarItem.opening(URL(filePath: "/tmp/Notes.txt", directoryHint: .notDirectory), as: .file)
        #expect(file.name == "Notes.txt" && file.icon == ["symbol": "doc"] && file.actions.first?.target == "/tmp/Notes.txt")
        let folder = CustomMenuBarItem.opening(URL(filePath: "/tmp/Work", directoryHint: .isDirectory), as: .file)
        #expect(folder.name == "Work" && folder.icon == ["symbol": "folder"] && !folder.usesAppIcon)
    }

    @Test("An item without a name is called after what it opens")
    func displayNames() {
        var link = CustomMenuBarItem.new(.link)
        #expect(link.displayName == "Untitled")
        link.actions[0].target = "https://example.com/docs"
        #expect(link.displayName == "example.com")
        link.actions[0].title = "Docs"
        #expect(link.displayName == "Docs")
        link.name = "Mine"
        #expect(link.displayName == "Mine")
        var shortcut = CustomMenuBarItem.new(.shortcut)
        shortcut.actions[0].target = "Resize"
        #expect(shortcut.displayName == "Resize")
    }
}
