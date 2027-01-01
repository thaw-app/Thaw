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

    @Test("Items dropped on a group from the page count as added, and members as unchanged")
    func dropsOnGroup() throws {
        grouping([items[0], items[1]]).group()
        link.deliver()
        let group = try #require(page.itemGroupManager.groupSet.groups.first)
        func drop(_ item: MenuBarItem) -> LayoutGroupNavigation.AddOutcome {
            LayoutGroupNavigation.add([item.uniqueIdentifier], to: group, manager: page.itemGroupManager, undoManager: nil) { $0 == .visible ? items : [] }
        }
        #expect(drop(items[0]) == .unchanged)
        #expect(drop(items[2]) == .added)
        #expect(app.itemGroupManager.groupSet.groups.first?.memberIdentifiers.count == 3)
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

    @Test("Spacers are added, changed and removed in the app, which a page shows before the app has answered")
    func spacers() throws {
        page.spacerManager.addSpacer(undoManager: page.layoutUndo)
        let id = try #require(app.spacerManager.spacers.first?.id)
        #expect(page.spacerManager.spacers.isEmpty)
        link.deliver()
        let before = link.statuses()
        page.spacerManager.setWidth(60, for: id, undoManager: page.layoutUndo)
        page.spacerManager.setMark(.dot, for: id, undoManager: page.layoutUndo)
        page.spacerManager.setText("Work", for: id, undoManager: page.layoutUndo)
        page.spacerManager.setColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1), for: id)
        link.deliver(before)
        #expect(page.spacerManager.spacers.first?.width == 60 && page.spacerManager.spacers.first?.text == "Work")
        let changed = try #require(app.spacerManager.spacers.first)
        #expect(changed.width == 60 && changed.mark == .dot && changed.text == "Work" && changed.color?.cgColor.components == [1, 0, 0, 1])

        page.spacerManager.removeSpacer(id: id, undoManager: page.layoutUndo)
        link.endStep()
        link.deliver()
        #expect(app.spacerManager.spacers.isEmpty && page.spacerManager.spacers.isEmpty)
        #expect(page.layoutHistory.history.removal != nil)
        #expect(!page.layoutUndo.canUndo)
    }

    @Test("Your items are added, edited and removed in the app, and a name being typed isn't taken back by an older one")
    func customItems() throws {
        page.customItems.add()
        link.deliver()
        let item = try #require(page.customItems.items.first)
        page.customItems.edit(item.id) { $0.name = "M" }
        let older = link.statuses()
        page.customItems.edit(item.id) { $0.name = "Ma" }
        link.deliver(older)
        #expect(page.customItems.items.first?.name == "Ma" && app.customItems.items.first?.name == "Ma")

        page.customItems.edit(item.id) {
            $0.icon = ["image": Data("not an image".utf8).base64EncodedString()]
            $0.click = .showMenu
        }
        #expect(app.customItems.items.first?.icon == item.icon && app.customItems.items.first?.click == .showMenu)
        page.customItems.remove(id: item.id)
        #expect(app.customItems.items.isEmpty)
    }

    @Test("The panel's items are edited in the app and shown at once, and an unreadable image keeps the icon")
    func customItemsPanel() {
        let item = CustomMenuBarItem(name: "Mail")
        let group = CustomItemsPanelContents.Group(items: [item])
        page.customItems.panel.apply(.addGroup(group))
        let older = link.statuses()
        page.customItems.panel.apply(.renameGroup(group.id, to: "Work"))
        link.deliver(older)
        #expect(page.customItems.panel.contents.groups.first?.name == "Work")
        #expect(app.customItems.panel.contents == page.customItems.panel.contents)

        var changed = item
        changed.name = "Post"
        changed.icon = ["image": Data("not an image".utf8).base64EncodedString()]
        page.customItems.panel.apply(.updateItem(changed))
        link.deliver()
        #expect(app.customItems.panel.contents.item(item.id)?.name == "Post")
        #expect(page.customItems.panel.contents.item(item.id)?.icon == item.icon)
    }

    @Test("An item is named and given an icon by the app, which undoes both, and data that isn't an image changes nothing")
    func namesAndIcons() throws {
        LayoutEditUndo.rename(items[0], to: "Mine", appState: page)
        #expect(items[0].customName == "Mine")
        #expect(!page.layoutUndo.canUndo)
        link.endStep()
        page.layoutHistory.undo()
        #expect(items[0].customName == nil)
        let sent = link.commands.count
        LayoutEditUndo.rename(items[0], to: nil, appState: page)
        #expect(link.commands.count == sent + 1, "Restore reaches the app even when the page still reads no name")

        // The step was closed by hand, so AppKit opens no other one until the next event.
        app.layoutUndo.beginUndoGrouping()
        defer { app.layoutUndo.endUndoGrouping() }
        let choices = MenuBarItemIconChoices.shared
        defer { choices.setImage(nil, for: items[1]) }
        let image = try #require(NSImage(systemSymbolName: "star", accessibilityDescription: nil))
        LayoutEditUndo.setIcon(image, for: items[1], appState: page)
        #expect(choices.image(for: items[1])?.isTemplate == true)
        link.toApp.send(.items(.setIcon(.init(png: Data("no".utf8), isTemplate: false), of: items[1])))
        #expect(choices.hasChoice(for: items[1]))
        LayoutEditUndo.setIcon(nil, for: items[1], appState: page)
        #expect(!choices.hasChoice(for: items[1]))
    }

    @Test("What the page is sent and what it changes is never saved by the settings process")
    func savesNothing() throws {
        let keys = [
            Defaults.Key.menuBarItemGroups.rawValue, GroupFolders.foldersKey, GroupFolders.stylesKey, GroupFolders.labelsKey,
            Defaults.Key.menuBarSpacers.rawValue, CustomMenuBarItems.storeKey, CustomItemSlot.labelsKey,
            CustomItemsPanelStore.storeKey,
        ]
        func saved() -> NSDictionary {
            Defaults.store.dictionaryRepresentation().filter { keys.contains($0.key) } as NSDictionary
        }
        grouping([items[0], items[1]]).group()
        let id = try #require(app.itemGroupManager.groupSet.groups.first?.id)
        app.groupFolders.restoreFolder(id)
        app.spacerManager.addSpacer()
        app.customItems.add()
        let state = link.statuses()
        app.itemGroupManager.rename(.user(id), to: "Work", members: [])
        app.spacerManager.addSpacer()
        try app.customItems.edit(#require(app.customItems.items.first?.id)) { $0.name = "Mail" }
        let before = saved()
        #expect(before.count >= 6)

        link.deliver(state)
        #expect(page.groupFolders.folderIDs == [id])
        #expect(page.spacerManager.spacers.count == 1 && page.customItems.items.first?.name != "Mail")
        link.isCut = true
        page.itemGroupManager.rename(.user(id), to: "Elsewhere", members: [])
        page.groupFolders.setStyle(GroupFolders.Style(image: .symbol("star")), for: id)
        page.groupFolders.restoreFolder(UUID())
        page.itemGroupManager.apply(.empty)
        try page.spacerManager.setWidth(90, for: #require(page.spacerManager.spacers.first?.id), undoManager: nil)
        try page.customItems.edit(#require(page.customItems.items.first?.id)) { $0.name = "Mine" }
        try page.customItems.remove(id: #require(page.customItems.items.first?.id))
        page.customItems.panel.apply(.addGroup(.init(name: "Elsewhere")))
        #expect(saved() == before)
    }

    @Test("A move or a grouping of an item that has quit is refused with a reason")
    func goneItem() async {
        link.world.seat([items[0]])
        LayoutItemMoves.move(items[2], to: .hidden, appState: page, recordsUndo: true)
        #expect(app.layoutFeedback.refusal != nil)

        app.layoutFeedback.clear()
        grouping([items[0], items[1]]).group()
        #expect(app.layoutFeedback.refusal != nil)
        #expect(app.itemGroupManager.groupSet == .empty)

        app.layoutFeedback.clear()
        grouping([items[1], items[2]]).group()
        let refusal = LayoutSelectionModel.refusal(for: .refused(.moveRefused), section: .hidden, itemName: { _ in nil })
        #expect(app.layoutFeedback.refusal?.title == refusal?.title, "it names their section though none of them is left")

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

    @Test("Arranging under Native hiding holds the app's overflow until Done, or until the settings process has gone")
    func nativeEdit() {
        let hold = app.itemManager.overflowArrangingHold
        let edit = NativeLayoutEdit()
        edit.begin(on: link.mirror.controller)
        #expect(edit.isEditing && hold.holders == 1)
        edit.end()
        #expect(!hold.isHeld)

        edit.begin(on: link.mirror.controller)
        #expect(hold.isHeld)
        link.feature.processEnded()
        #expect(!hold.isHeld)
    }

    @Test("A reset runs in the app, and one that never started says so on the page as it does in the app")
    func reset() async {
        app.menuBarManager.sectionController = InertSectionController()
        let inApp = await LayoutResetFlow.reset(to: .hidden, itemManager: app.itemManager)
        #expect(inApp.isError)
        #expect(await LayoutResetFlow.reset(to: .hidden, remote: link.toApp) == inApp)
    }

    @Test("The page knows of the app's unreadable record, and of its going, though the settings process has none itself")
    func unreadableRecord() throws {
        let experiment = page.menuBarManager.nativeAppHidingExperiment
        var conditions = LayoutState.Conditions()
        for isUnreadable in [true, false] {
            conditions.nativeHiding.recordNeedsAttention = isUnreadable
            conditions.nativeHiding.lastError = isUnreadable ? "Unreadable" : nil
            try link.deliver([LayoutSettingsLink.conditions: #require(SettingsLinkPayload.encode(conditions))])
            #expect(experiment.journalNeedsAttention == isUnreadable)
            #expect(experiment.lastError == conditions.nativeHiding.lastError)
        }
    }
}
