//
//  CoveredBarFolderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import Testing
@testable import Thaw
@testable import ThawBar

/// Folders on the Thaw Bar, whose members are photographed beneath the cover as the section's items are.
@MainActor
@Suite("Live pictures of a folder's members", .serialized, .scratchDefaults)
struct CoveredBarFolderTests {
    private typealias World = LayoutEditorWorld

    private func monitor(_ names: [String] = ["cpu", "network"]) -> [MenuBarItem] {
        names.map { World.item(MenuBarItemTag(namespace: .string("com.example.monitor"), title: $0, instanceIndex: 0)) }
    }

    @Test("A folder under the open bar is told of with its section, and closing it leaves the section")
    func hangingFolder() async throws {
        let screen = try #require(NSScreen.main)
        let world = World()
        let members = monitor(), other = World.item("Other")
        world.seat([other], in: .hidden)
        world.seat(members, in: .alwaysHidden)
        let group = try #require(world.appState.itemGroupManager.createGroup(name: "Monitor", items: members))
        world.appState.groupFolders.restoreFolder(group.id)
        world.appState.groupFolders.setStyle(GroupFolders.Style(keepsInHidden: true), for: group.id)
        let manager = world.appState.menuBarManager
        let bar = manager.thawBarPanel
        defer { bar.close() }
        for panel in [bar, manager.folderBarPanel] {
            panel.dismissesOnOutsideClick = false
            panel.performSetup(
                with: world.appState,
                displayInvalidations: Empty<Void, Never>(completeImmediately: false),
                displaySettlements: Empty<EnvironmentChange, Never>(completeImmediately: false)
            )
        }
        let source = ThawBarItemSource(appState: world.appState, section: .hidden, foldsKeptFolders: true)
        let entry = ThawBarEntry(item: GroupFolders.entryItem(for: group.id))
        bar.show(section: .hidden, on: screen)
        let covered = try #require(world.appState.itemManager.coveredBar)
        #expect(covered.contents == .init(section: .hidden))

        #expect(await source.open(entry, with: .left, on: screen.displayID))
        #expect(covered.contents == .init(section: .hidden, folder: members.map(\.canonicalIdentifier)))
        let hanging = try #require(bar.openFolderBar)
        let frame = hanging.frame
        await covered.task?.value
        #expect(bar.openFolderBar === hanging && hanging.frame == frame, "the folder stays where it opened")

        #expect(await source.open(entry, with: .left, on: screen.displayID))
        #expect(covered.contents == .init(section: .hidden))
        #expect(await source.open(entry, with: .left, on: screen.displayID))
        bar.close()
        #expect(covered.contents == nil, "the bar takes its folder along")
        #expect(covered.closedFolder == nil)
        await covered.task?.value
    }

    @Test("The members are found in Always Hidden, and come from what was listed while the item list is short")
    func members() {
        let world = World()
        let members = monitor(["cpu", "network", "memory"])
        world.seat(members, in: .alwaysHidden)
        let covered = CoveredBar(appState: world.appState)
        let identifiers = [members[2], members[0], members[1]].map(\.canonicalIdentifier)
        #expect(covered.folderItems(identifiers, listed: [:]).map(\.tag.title) == ["memory", "cpu", "network"])

        world.seat([members[0]], in: .alwaysHidden)
        #expect(covered.folderItems(identifiers, listed: [:]).map(\.tag.title) == ["cpu"])
        #expect(covered.folderItems(identifiers, listed: [.alwaysHidden: members]).map(\.tag.title) == ["memory", "cpu", "network"])
        #expect(covered.completing([members[0]], ofFolder: identifiers) == [members[0]], "uncovered, the item list is right")
    }

    @Test("An item the list has now is taken over the one from before, and strangers are left out")
    func currentItemsWin() {
        let old = monitor(), new = monitor(["network"])
        let found = CoveredBar.items(of: old.map(\.canonicalIdentifier), in: new, orElse: old + [World.item("Other")])
        #expect(found.map(\.windowID) == [old[0].windowID, new[0].windowID])
    }

    @Test("The folder's apps come first, the section's keep theirs, and the usual rules pick among them")
    func targets() {
        let members = monitor(), sensors = World.pair(), still = World.item("Still")
        // With Always Hidden off, Hidden lists the members as well.
        let items = CoveredBarTargets.items(ofFolder: members, thenOf: [still, sensors[0], members[0], sensors[1], members[1]])
        #expect(items == members + [still] + sensors)
        let apps = CoveredBarTargets.apps(among: items.map { .init(identifier: $0.uniqueIdentifier, app: $0.tag.namespace.description, changes: false) })
        #expect(apps == ["com.example.monitor", "com.example.Pair"])
        #expect(CoveredBarTargets.items(ofFolder: [], thenOf: sensors) == sensors)
    }

    @Test("A press on the open folder's icon closes it, whichever of the two is seen first, and any other does not")
    func pressOnFolderIcon() {
        let folder = ["com.example.monitor:cpu"], other = ["com.example.other:0"]
        let isOpen = { (contents: CoveredBar.Contents?, closed: [String]?, closedAt: TimeInterval) in
            CoveredBar.isFolderOpen(folder, in: contents, orClosed: closed, at: closedAt, byPressAt: 100)
        }
        #expect(isOpen(.init(folder: folder), nil, 0))
        #expect(isOpen(nil, folder, 100.01))
        #expect(!isOpen(nil, folder, 99))
        #expect(!isOpen(nil, other, 100.01))
        #expect(!isOpen(.init(folder: other), nil, 0))
        #expect(!isOpen(.init(section: .hidden), nil, 0))
    }
}
