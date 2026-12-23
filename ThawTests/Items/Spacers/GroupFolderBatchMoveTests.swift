//
//  GroupFolderBatchMoveTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

/// Moves of several Layout items at once that take a folder along.
@MainActor
@Suite("Moving folders with several items", .scratchDefaults)
struct GroupFolderBatchMoveTests {
    /// Alpha and Beta in a folder, and Gamma on its own in Hidden.
    @MainActor
    private struct Folder {
        let world = LayoutEditorWorld()
        let members = [LayoutEditorWorld.item("Alpha"), LayoutEditorWorld.item("Beta")]
        let other = LayoutEditorWorld.item("Gamma")
        let controller = RecordingSectionController()
        let id: UUID
        let icon: MenuBarItem

        init(keptInHidden: Bool) throws {
            let appState = world.appState
            id = try #require(appState.itemGroupManager.createGroup(name: "Duo", items: members)).id
            icon = LayoutEditorWorld.item(GroupFolders.entryItem(for: id).tag)
            appState.settings.layout.enableAlwaysHiddenSection = true
            appState.menuBarManager.sectionController = controller
            appState.groupFolders.restoreFolder(id)
            appState.groupFolders.setStyle(GroupFolders.Style(keepsInHidden: keptInHidden), for: id)
            world.seat(members, in: keptInHidden ? .alwaysHidden : .hidden)
            world.seat(keptInHidden ? [other] : members + [other], in: .hidden)
            if !keptInHidden {
                world.seat([], in: .alwaysHidden)
                world.seat([icon])
            }
        }

        /// Connects the folders to the app. Only for a folder that stays in Hidden: one that leaves gets a real menu bar icon.
        func connect() {
            let displays = world.appState.settings.displaySettings
            displays.configurations = [:]
            displays.globalConfiguration = .defaultConfiguration.withUseThawBar(true)
            world.appState.groupFolders.performSetup(with: world.appState)
        }

        var isKept: Bool {
            world.appState.groupFolders.isKeptInHidden(id)
        }

        func move(_ items: [MenuBarItem], to section: MenuBarSectionName) async -> LayoutBatchMoveOutcome {
            await LayoutBatchMoveExecutor(appState: world.appState)
                .run(LayoutBatchMove(itemIDs: items.map(\.uniqueIdentifier), section: section, placement: .end))
        }
    }

    private func isMoved(_ outcome: LayoutBatchMoveOutcome) -> Bool {
        if case .moved = outcome { true } else { false }
    }

    @Test("Moving all items of a folder in Hidden to Visible moves the folder there")
    func membersToVisible() async throws {
        let folder = try Folder(keptInHidden: true)
        #expect(await isMoved(folder.move(folder.members, to: .visible)))
        #expect(!folder.isKept)
        #expect(!folder.controller.sectionAssignments.contains { $0.0 == .visible }, "its items stay behind its icon")
    }

    @Test("Other items moved with a folder go to Visible themselves")
    func mixedToVisible() async throws {
        let folder = try Folder(keptInHidden: true)
        #expect(await isMoved(folder.move(folder.members + [folder.other], to: .visible)))
        #expect(!folder.isKept)
        #expect(folder.controller.sectionAssignments.filter { $0.0 == .visible }.map(\.1) == [folder.other.uniqueIdentifier])
    }

    @Test("A link that moves a folder waits only for the items that go to Visible")
    func barFollowsOtherItems() throws {
        let folder = try Folder(keptInHidden: true)
        let appState = folder.world.appState
        let items = folder.members + [folder.other]
        let plan = try LayoutBatchMove(itemIDs: items.map(\.uniqueIdentifier), section: .visible, placement: .end)
            .plan(in: LayoutBatchMoveExecutor.snapshot(appState: appState)).get()
        #expect(LayoutBatchMoveExecutor(appState: appState).barPlan(plan).targetOrder == [folder.other.uniqueIdentifier])
    }

    @Test("A folder's icon moved to Visible with another item leaves Hidden")
    func iconToVisible() async throws {
        let folder = try Folder(keptInHidden: true)
        #expect(await isMoved(folder.move([folder.icon, folder.other], to: .visible)))
        #expect(!folder.isKept)
    }

    @Test("A folder's icon moved to Hidden is kept there, where it was put")
    func iconToHidden() async throws {
        let folder = try Folder(keptInHidden: false)
        #expect(await isMoved(folder.move([folder.icon], to: .hidden)))
        #expect(folder.isKept)
        #expect(folder.controller.sectionAssignments.isEmpty, "macOS can't hide one of Thaw's icons")
    }

    @Test("A folder's icon moved into Hidden among other items is listed where it was put")
    func iconPlacedInHidden() async throws {
        let folder = try Folder(keptInHidden: false)
        let appState = folder.world.appState
        let outcome = await LayoutBatchMoveExecutor(appState: appState)
            .run(LayoutBatchMove(itemIDs: [folder.icon.uniqueIdentifier], section: .hidden, placement: .after(folder.members[0].uniqueIdentifier)))
        #expect(isMoved(outcome), "\(outcome)")
        #expect(folder.isKept)
        let listed = appState.groupFolders.listing([folder.other], in: .hidden, .init(appState: appState))
        #expect(listed == [GroupFolders.entryItem(for: folder.id), folder.other])
    }

    @Test("A folder in Hidden moved with a selection keeps its new place")
    func keptIconReordered() async throws {
        let folder = try Folder(keptInHidden: true)
        let entry = GroupFolders.entryItem(for: folder.id)
        let folders = folder.world.appState.groupFolders
        folders.setStyle(GroupFolders.Style(keepsInHidden: true, hiddenPlace: [folder.other.canonicalIdentifier]), for: folder.id)
        _ = await LayoutBatchMoveExecutor(appState: folder.world.appState)
            .run(LayoutBatchMove(itemIDs: [entry.uniqueIdentifier], section: .hidden, placement: .start))
        #expect(folders.style(for: folder.id).hiddenPlace == [])
    }

    @Test("Layout offers a folder only the sections it can be in")
    func offeredSections() throws {
        let kept = try Folder(keptInHidden: true)
        kept.connect()
        let snapshot = LayoutBatchMoveExecutor.snapshot(appState: kept.world.appState)
        #expect(snapshot.entry(kept.icon.uniqueIdentifier)?.assignableSections == [.visible, .hidden])
        for member in kept.members {
            #expect(snapshot.entry(member.uniqueIdentifier)?.assignableSections == [.visible, .alwaysHidden])
        }
        #expect(snapshot.entry(kept.other.uniqueIdentifier)?.assignableSections.contains(.hidden) == true)
    }

    @Test("Moving a folder's items with a selection is one undo step that puts the folder back")
    func undoAndRedo() async throws {
        let folder = try Folder(keptInHidden: true)
        let appState = folder.world.appState
        let selection = LayoutSelectionModel(announce: { _ in })
        selection.update([.init(memberIDs: folder.members.map(\.uniqueIdentifier), isSelectable: true)], in: .alwaysHidden)
        selection.click(folder.members[0].uniqueIdentifier, in: .alwaysHidden, kind: .replace)
        try #require(selection.count == 2)

        LayoutSelectionActions(selection: selection, appState: appState).move(to: .visible, placement: .end)
        await settle { !folder.isKept && appState.layoutUndo.canUndo }
        #expect(!folder.isKept)

        appState.layoutUndo.undo()
        await settle { folder.isKept }
        #expect(folder.isKept)
        #expect(!appState.layoutUndo.canUndo, "one step for the whole move")
        #expect(appState.layoutFeedback.refusal == nil)

        appState.layoutUndo.redo()
        await settle { !folder.isKept }
        #expect(!folder.isKept)
    }

    @Test("A folder's items refused by Hidden get the folder's explanation, not macOS's")
    func refusalExplainsFolder() async throws {
        let folder = try Folder(keptInHidden: true)
        let appState = folder.world.appState
        let selection = LayoutSelectionModel(announce: { _ in })
        selection.update([.init(memberIDs: folder.members.map(\.uniqueIdentifier), isSelectable: true)], in: .alwaysHidden)
        selection.click(folder.members[0].uniqueIdentifier, in: .alwaysHidden, kind: .replace)

        let member = folder.members[0].uniqueIdentifier
        selection.makeMover = { _ in { _ in .refused(.notMovable(member, .hidden)) } }
        LayoutSelectionActions(selection: selection, appState: appState).move(to: .hidden, placement: .end)
        await settle { appState.layoutFeedback.refusal != nil }
        #expect(folder.isKept)
        #expect(appState.layoutFeedback.refusal?.message == LayoutBarFeedbackCenter.folderBelongsInHidden(name: "", section: .hidden).message)
    }

    private func settle(_ condition: () -> Bool) async {
        for _ in 0 ..< 300 where !condition() {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}
