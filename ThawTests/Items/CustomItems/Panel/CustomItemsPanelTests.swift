//
//  CustomItemsPanelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@Suite("What the Your Items panel holds")
struct CustomItemsPanelContentsTests {
    private typealias Group = CustomItemsPanelContents.Group

    private let mail = CustomMenuBarItem(name: "Mail")
    private let notes = CustomMenuBarItem(name: "Notes")
    private let docs = CustomMenuBarItem(name: "Docs")

    private func names(_ contents: CustomItemsPanelContents) -> [[String]] {
        contents.groups.map { $0.items.map(\.name) }
    }

    @Test("Starts empty, and reads back what was written")
    func roundTrip() throws {
        #expect(CustomItemsPanelContents().groups.isEmpty)
        let contents = CustomItemsPanelContents(groups: [Group(name: "Work", items: [mail, notes])])
        let read = try JSONDecoder().decode(CustomItemsPanelContents.self, from: JSONEncoder().encode(contents))
        #expect(read == contents)
    }

    @Test("A group or an item this build can't read is left out, and missing fields take defaults")
    func lenientDecoding() throws {
        let json = """
        {"groups": [
          {"id": "6F9B1D6E-0D8A-4D2B-9C55-2E8C9D3F7A10", "items": [
            {"id": "8C2D7A51-3F1E-4B6A-A9C4-7D5E2F1B0C99", "name": "Mail", "slot": 2},
            {"name": "No id"},
            {"id": "8C2D7A51-3F1E-4B6A-A9C4-7D5E2F1B0C99", "name": "Twice"}
          ]},
          {"name": "No id"},
          {"id": "1A2B3C4D-5E6F-4A1B-8C2D-3E4F5A6B7C8D", "name": "Empty"}
        ]}
        """
        let contents = try JSONDecoder().decode(CustomItemsPanelContents.self, from: Data(json.utf8))
        #expect(contents.groups.map(\.name) == ["", "Empty"])
        #expect(names(contents) == [["Mail"], []])
        #expect(contents.items.first?.slot == nil, "nothing in the panel holds a menu bar slot")
    }

    @Test("Takes more items than the menu bar has slots, each once")
    func unlimitedItems() {
        let group = Group()
        var contents = CustomItemsPanelContents()
        contents.apply(.addGroup(group))
        contents.apply(.addGroup(group))
        let items = (1 ... 12).map { CustomMenuBarItem(slot: 1, name: "Item \($0)") }
        for item in items + items.prefix(1) {
            contents.apply(.addItem(item, to: group.id))
        }
        #expect(contents.groups.count == 1)
        #expect(contents.items.map(\.id) == items.map(\.id))
        #expect(contents.items.allSatisfy { $0.slot == nil })
    }

    @Test("Items are changed, moved between groups and removed")
    func itemEdits() {
        let work = Group(items: [mail, notes])
        let home = Group(items: [docs])
        var contents = CustomItemsPanelContents(groups: [work, home])

        contents.apply(.moveItem(notes.id, to: work.id, before: mail.id))
        #expect(names(contents) == [["Notes", "Mail"], ["Docs"]])
        contents.apply(.moveItem(notes.id, to: work.id, before: nil))
        #expect(names(contents) == [["Mail", "Notes"], ["Docs"]])
        contents.apply(.moveItem(mail.id, to: home.id, before: docs.id))
        #expect(names(contents) == [["Notes"], ["Mail", "Docs"]])

        var renamed = mail
        renamed.name = "Post"
        contents.apply(.updateItem(renamed))
        #expect(contents.item(mail.id)?.name == "Post")
        contents.apply(.removeItem(docs.id))
        #expect(names(contents) == [["Notes"], ["Post"]])
    }

    @Test("Groups are named, moved and removed with their items")
    func groupEdits() {
        let groups = [Group(name: "A", items: [mail]), Group(name: "B"), Group(name: "C")]
        var contents = CustomItemsPanelContents(groups: groups)
        contents.apply(.moveGroup(groups[2].id, before: groups[0].id))
        #expect(contents.groups.map(\.name) == ["C", "A", "B"])
        contents.apply(.moveGroup(groups[2].id, before: nil))
        contents.apply(.renameGroup(groups[1].id, to: "Home"))
        #expect(contents.groups.map(\.name) == ["A", "Home", "C"])
        contents.apply(.removeGroup(groups[0].id))
        #expect(contents.groups.map(\.name) == ["Home", "C"] && contents.items.isEmpty)
    }

    @Test("Each item and group moves one place at a time, and no further than the ends")
    func moves() {
        let groups = [Group(items: [mail, notes, docs]), Group()]
        let contents = CustomItemsPanelContents(groups: groups)
        func after(_ edit: CustomItemsPanelEdit?) -> CustomItemsPanelContents? {
            edit.map { edit in
                var changed = contents
                changed.apply(edit)
                return changed
            }
        }
        #expect(contents.moves(ofItem: mail.id).up == nil && contents.moves(ofItem: docs.id).down == nil)
        #expect(after(contents.moves(ofItem: mail.id).down).map(names) == [["Notes", "Mail", "Docs"], []])
        #expect(after(contents.moves(ofItem: notes.id).down).map(names) == [["Mail", "Docs", "Notes"], []])
        #expect(after(contents.moves(ofItem: docs.id).up).map(names) == [["Mail", "Docs", "Notes"], []])
        #expect(after(contents.moves(ofGroup: groups[0].id).down)?.groups.map(\.id) == [groups[1].id, groups[0].id])
        #expect(contents.moves(ofGroup: groups[0].id).up == nil && contents.moves(ofItem: UUID()) == .init())
    }

    @Test("An edit naming something that is gone, or a move onto itself, changes nothing")
    func staleEdits() {
        let group = Group(items: [mail, notes])
        let contents = CustomItemsPanelContents(groups: [group, Group()])
        let gone = UUID()
        let edits: [CustomItemsPanelEdit] = [
            .renameGroup(gone, to: "X"), .removeGroup(gone), .moveGroup(gone, before: nil), .moveGroup(group.id, before: group.id),
            .addItem(docs, to: gone), .updateItem(docs), .removeItem(docs.id),
            .moveItem(docs.id, to: group.id, before: nil), .moveItem(mail.id, to: gone, before: nil),
            .moveItem(mail.id, to: group.id, before: mail.id),
            .moveGroup(group.id, before: gone), .moveItem(mail.id, to: group.id, before: gone),
        ]
        for edit in edits {
            var changed = contents
            changed.apply(edit)
            #expect(changed == contents, "\(edit)")
        }
    }
}

@MainActor
@Suite("Saving the Your Items panel", .serialized, .scratchDefaults)
struct CustomItemsPanelStoreTests {
    @Test("Saves each change under its own key, and leaves the menu bar's list alone")
    func saves() {
        let store = CustomItemsPanelStore()
        #expect(store.contents == CustomItemsPanelContents())
        let group = CustomItemsPanelContents.Group(name: "Work", items: [CustomMenuBarItem(name: "Mail")])
        store.apply(.addGroup(group))
        #expect(CustomItemsPanelStore().contents == store.contents)
        #expect(CustomItemsPanelStore().contents.groups == [group])
        #expect(Defaults.store.data(forKey: CustomMenuBarItems.storeKey) == nil)
    }

    @Test("Data that can't be read leaves the panel empty")
    func unreadable() {
        Defaults.store.set(Data("no".utf8), forKey: CustomItemsPanelStore.storeKey)
        #expect(CustomItemsPanelStore().contents == CustomItemsPanelContents())
    }
}
