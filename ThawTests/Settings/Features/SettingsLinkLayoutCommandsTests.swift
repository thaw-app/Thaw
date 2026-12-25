//
//  SettingsLinkLayoutCommandsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Settings process link, Layout commands", .serialized, .scratchDefaults)
struct SettingsLinkLayoutCommandsTests {
    private let link = LayoutPageLink()
    private let items = ["A", "B", "C"].map { LayoutEditorWorld.item($0) }

    private var app: AppState {
        link.app
    }

    private var page: AppState {
        link.page
    }

    init() {
        app.menuBarManager.sectionController = RecordingSectionController()
        link.world.seat(items)
        page.itemManager.itemCache = app.itemManager.itemCache
    }

    private func grouping(_ grouped: [MenuBarItem]) -> LayoutSelectionGrouping {
        LayoutSelectionGrouping(items: grouped, sectionItems: items, manager: page.itemGroupManager, undoManager: page.layoutUndo)
    }

    @Test("Items grouped on the page are grouped and can be undone in the app, and only the app has the step")
    func groupsAndUndoes() throws {
        grouping([items[0], items[1]]).group()
        #expect(app.itemGroupManager.groupSet.groups.map(\.memberIdentifiers) == [items.prefix(2).map(\.uniqueIdentifier)])
        #expect(page.itemGroupManager.groupSet == .empty)
        link.endStep()
        link.deliver()
        #expect(page.itemGroupManager.groupSet == app.itemGroupManager.groupSet)
        #expect(page.layoutHistory.canUndo && !page.layoutUndo.canUndo)

        page.layoutHistory.undo()
        #expect(app.itemGroupManager.groupSet == .empty)
        #expect(app.layoutHistory.canRedo)
        page.layoutHistory.redo()
        #expect(app.itemGroupManager.groupSet.groups.count == 1)

        let sent = try #require(link.commands.last)
        app.layoutHistory.undo()
        link.feature.commands[LayoutSettingsLink.command]?(sent)
        #expect(app.itemGroupManager.groupSet == .empty, "a command that arrives twice runs once")
    }

    @Test("A group edit shows on the page at once, and a state from before it doesn't take it back")
    func editingGroups() throws {
        grouping([items[0], items[1]]).group()
        link.deliver()
        let before = link.statuses()
        let id = try #require(page.itemGroupManager.groupSet.groups.first?.id)
        page.itemGroupManager.rename(.user(id), to: "Work", members: [])
        link.deliver(before)
        #expect(page.itemGroupManager.groupSet.groups.first?.name == "Work")
        #expect(app.itemGroupManager.groupSet.groups.first?.name == "Work")

        app.itemGroupManager.rename(.user(id), to: "Play", members: [])
        LayoutEditUndo.editGroups("Remove from Group", manager: page.itemGroupManager, undoManager: page.layoutUndo) {
            page.itemGroupManager.removeMember(items[0])
        }
        #expect(app.itemGroupManager.groupSet.groups.first?.name == "Play", "groups the page hadn't seen aren't overwritten")
        link.deliver()
        #expect(page.itemGroupManager.groupSet == app.itemGroupManager.groupSet)
    }

    @Test("A folder icon picked on the page is saved small, or not at all, and the folder stays where the app has it")
    func folderIcon() throws {
        let created = try #require(app.itemGroupManager.createGroup(name: "Work", items: Array(items.prefix(2))))
        app.groupFolders.restoreFolder(created.id)
        var kept = GroupFolders.Style()
        kept.hiddenPlace = ["a"]
        app.groupFolders.setStyle(kept, for: created.id)
        link.deliver()

        var style = page.groupFolders.style(for: created.id)
        style.choose(.symbol("star"))
        style.hiddenPlace = nil
        page.groupFolders.setStyle(style, for: created.id)
        #expect(page.groupFolders.style(for: created.id) == style)
        #expect(app.groupFolders.style(for: created.id).image == .symbol("star"))
        #expect(app.groupFolders.style(for: created.id).hiddenPlace == ["a"])

        style.choose(.data(Data("not an image".utf8)))
        page.groupFolders.setStyle(style, for: created.id)
        link.deliver()
        #expect(app.groupFolders.style(for: created.id).image == .symbol("star"))
        #expect(page.groupFolders.style(for: created.id).image == .symbol("star"))
    }

    @Test("What the page is sent and what it changes is never saved by the settings process")
    func savesNothing() throws {
        let keys = [Defaults.Key.menuBarItemGroups.rawValue, GroupFolders.foldersKey, GroupFolders.stylesKey, GroupFolders.labelsKey]
        func saved() -> NSDictionary {
            Defaults.store.dictionaryRepresentation().filter { keys.contains($0.key) } as NSDictionary
        }
        grouping([items[0], items[1]]).group()
        let id = try #require(app.itemGroupManager.groupSet.groups.first?.id)
        app.groupFolders.restoreFolder(id)
        let state = link.statuses()
        app.itemGroupManager.rename(.user(id), to: "Work", members: [])
        let before = saved()
        #expect(before.count >= 3)

        link.deliver(state)
        #expect(page.groupFolders.folderIDs == [id])
        link.isCut = true
        page.itemGroupManager.rename(.user(id), to: "Elsewhere", members: [])
        page.groupFolders.setStyle(GroupFolders.Style(image: .symbol("star")), for: id)
        page.groupFolders.restoreFolder(UUID())
        page.itemGroupManager.apply(.empty)
        #expect(saved() == before)
    }

    @Test("A move or a grouping of an item that has quit is refused with a reason")
    func goneItem() async {
        link.world.seat([items[0]])
        MenuBarSearchItemActions.move(items[2], to: .hidden, appState: page, recordsUndo: true)
        #expect(app.layoutFeedback.refusal != nil)

        app.layoutFeedback.clear()
        grouping([items[0], items[1]]).group()
        #expect(app.layoutFeedback.refusal != nil)
        #expect(app.itemGroupManager.groupSet == .empty)

        let move = LayoutBatchMove(itemIDs: [items[2].uniqueIdentifier], section: .hidden, placement: .end)
        let outcome = await link.toApp.mover(restoring: [])(move)
        #expect(LayoutSelectionModel.leftItemsInPlace(outcome))
        #expect(!app.layoutUndo.canUndo)
    }

    @Test("Undoing a removal undoes nothing once another step came after it, and a new settings process is listened to again")
    func removalAndRestart() throws {
        app.layoutUndo.registerUndo(withTarget: app) { _ in }
        link.endStep()
        page.layoutHistory.undo(LayoutHistory.Removal(step: 99, message: "Gone"))
        #expect(app.layoutHistory.canUndo)

        link.feature.processEnded()
        let message = LayoutCommandLink.Message(number: 1, command: .undo(removal: nil))
        try link.feature.commands[LayoutSettingsLink.command]?(#require(SettingsLinkPayload.encode(message)))
        #expect(!app.layoutHistory.canUndo)
    }
}
