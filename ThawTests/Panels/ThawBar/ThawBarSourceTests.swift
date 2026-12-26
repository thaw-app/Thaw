//
//  ThawBarSourceTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import os
import Testing
@testable import Thaw
@testable import ThawBar

/// A Thaw Bar item asks its source to open it and for its menu, so the bar never reaches into the app.
@MainActor
@Suite("Thaw Bar item through its source", .serialized, .scratchDefaults, .skippedOnCI)
struct ThawBarItemThroughSourceTests {
    private typealias World = LayoutEditorWorld

    private nonisolated struct Open: Equatable {
        let entry: ThawBarEntry
        let button: CGMouseButton
        let display: CGDirectDisplayID
    }

    @MainActor
    private final class RecordingSource: ThawBarSource {
        let opens: AsyncStream<Open>
        private let openContinuation: AsyncStream<Open>.Continuation
        var menu: NSMenu?
        var keepsOpen = false
        private(set) var openCount = 0
        private(set) var menuRequests: [ThawBarEntry] = []

        init() {
            (opens, openContinuation) = AsyncStream.makeStream()
        }

        let hasFoundItems = true
        let canShowPictures = true

        func entries(on _: CGDirectDisplayID) -> [ThawBarEntry] {
            []
        }

        func picture(for _: ThawBarEntry) -> MenuBarItemDisplayImage? {
            nil
        }

        func open(_ entry: ThawBarEntry, with button: CGMouseButton, on display: CGDirectDisplayID) async -> Bool {
            openCount += 1
            openContinuation.yield(Open(entry: entry, button: button, display: display))
            return true
        }

        func menu(for entry: ThawBarEntry) -> NSMenu? {
            menuRequests.append(entry)
            return menu
        }

        func name(for entry: ThawBarEntry) -> String {
            entry.item.title ?? entry.id
        }

        func keepsBarOpen(for _: ThawBarEntry) -> Bool {
            keepsOpen
        }

        var emptyState: ThawBarEmptyState? {
            nil
        }

        var failureAction: ThawBarAction? {
            nil
        }
    }

    private let world = World()
    /// Kept here, because a click holds its host weakly and does nothing once it's gone.
    private let host: ThawBarAppHost
    private let source = RecordingSource()
    private let entry = ThawBarEntry(item: World.item("Alpha"))

    init() {
        host = ThawBarAppHost(appState: world.appState)
    }

    private var view: ThawBarItemView {
        ThawBarItemView(
            source: source,
            host: host,
            entry: entry,
            section: .hidden,
            displayID: 7,
            sizing: ThawBarItemSize(fittingHeight: 22),
            tooltipDelay: 60,
            displayImage: nil
        )
    }

    @Test("A click opens the entry through the source, with its button and the bar's display")
    func clickOpensThroughSource() async {
        view.clickAction(with: .right)()
        var opens = source.opens.makeAsyncIterator()
        #expect(await opens.next() == Open(entry: entry, button: .right, display: 7))
    }

    @Test("VoiceOver's Right-click on an entry that keeps the bar open, a folder, asks for its menu and doesn't open it")
    func secondaryActionOnFolderAsksForMenu() async throws {
        source.keepsOpen = true
        view.clickAction(with: .right)()
        try await Task.sleep(for: .milliseconds(100))
        #expect(source.menuRequests == [entry])
        #expect(source.openCount == 0)
    }

    @Test("Option-right-click shows the source's menu for the entry, or the app's own when it has none")
    func menuComesFromSource() {
        #expect(view.thawMenuProvider() == nil)
        let menu = NSMenu()
        source.menu = menu
        #expect(view.thawMenuProvider() === menu)
        #expect(source.menuRequests == [entry, entry])
    }
}

/// Thaw's source: the item manager's items, its click, and the menu Layout and search offer.
@MainActor
@Suite("Thaw's Thaw Bar source", .serialized, .scratchDefaults)
struct ThawBarItemSourceTests {
    private typealias World = LayoutEditorWorld

    @Test("Lists a section's items, or an open folder's members in folder order")
    func listsSectionOrFolder() {
        let world = World()
        let items = ["Alpha", "Beta", "Gamma"].map(World.item)
        world.seat(items, in: .hidden)
        let section = ThawBarItemSource(appState: world.appState, section: .hidden)
        #expect(section.entries(on: CGMainDisplayID()) == items.map(ThawBarEntry.init))

        let members = [items[2], items[0]].map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) }
        let folder = ThawBarItemSource(appState: world.appState, section: .hidden, folderMembers: members)
        #expect(folder.entries(on: CGMainDisplayID()).map(\.item) == [items[2], items[0]])
    }

    @Test("Has found items once the item cache holds any")
    func foundItemsFollowTheCache() {
        let world = World()
        let source = ThawBarItemSource(appState: world.appState, section: .hidden)
        #expect(!source.hasFoundItems)
        world.seat([World.item("Alpha")], in: .visible)
        #expect(source.hasFoundItems, "items in another section still mean the menu bar has been read")
    }

    @Test("A picture is the item's capture, or its icon until one is taken, and the bar redraws when one lands")
    func picturesFollowTheCache() throws {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha], in: .hidden)
        let source = ThawBarItemSource(appState: world.appState, section: .hidden)
        let entry = ThawBarEntry(item: alpha)
        guard case .icon = source.picture(for: entry) else {
            Issue.record("an item without a capture should show its icon")
            return
        }
        #expect(source.canShowPictures, "icons stand in, so missing captures don't block the bar")

        let redrew = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = source.picture(for: entry)
        } onChange: {
            redrew.withLock { $0 = true }
        }
        let glyph = try ItemsFixture.glyph(width: 16, height: 16)
        world.appState.imageCache.setCapture(glyph, for: alpha.tag)
        #expect(redrew.withLock { $0 })
        guard case let .capture(capture) = source.picture(for: entry) else {
            Issue.record("a usable capture should replace the icon")
            return
        }
        #expect(capture as? MenuBarItemGlyphCapture == glyph)
    }

    @Test("An item opened before the section controller is set up reports that it didn't open")
    func openWithoutSetup() async {
        let world = World()
        let source = ThawBarItemSource(appState: world.appState, section: .hidden)
        let opened = await source.open(ThawBarEntry(item: World.item("Alpha")), with: .left, on: CGMainDisplayID())
        #expect(!opened)
    }

    @Test("Option-right-click offers Thaw's item menu, ending with a way into Layout settings")
    func offersThawsMenu() throws {
        let world = World()
        let source = ThawBarItemSource(appState: world.appState, section: .hidden)
        let menu = try #require(source.menu(for: ThawBarEntry(item: World.item("Alpha"))))
        #expect(menu.items.last?.title == String(localized: "Open Layout Settings…"))
    }

    @Test("Rearranging the bar saves the section's order, and a move that changes nothing or is in a folder saves none")
    func reorderSavesOrder() {
        let world = World()
        let items = ["Alpha", "Beta", "Gamma"].map(World.item)
        world.seat(items, in: .hidden)
        let ids = items.map(\.uniqueIdentifier)
        let controller = RecordingSectionController(order: [.hidden: ids, .visible: ["com.example.other:Other"]])
        controller.commitsOrders = true
        world.appState.menuBarManager.sectionController = controller
        let entries = items.map(ThawBarEntry.init)

        let source = ThawBarItemSource(appState: world.appState, section: .hidden)
        #expect(source.reorder(entries[0], nextTo: entries[2], after: true))
        #expect(controller.sectionItemOrder == [.hidden: [ids[1], ids[2], ids[0]], .visible: ["com.example.other:Other"]])

        #expect(!source.reorder(entries[0], nextTo: entries[0], after: true))
        let folder = ThawBarItemSource(appState: world.appState, section: .hidden, folderMembers: ids)
        #expect(!folder.reorder(entries[1], nextTo: entries[2], after: true))
        #expect(controller.sectionItemOrder[.hidden] == [ids[1], ids[2], ids[0]])
    }

    @Test("Layout's undo takes back a move made in the bar, and redo makes it again")
    func reorderIsUndoneInLayout() {
        let world = World()
        let items = ["Alpha", "Beta", "Gamma"].map(World.item)
        world.seat(items, in: .hidden)
        let ids = items.map(\.uniqueIdentifier)
        let controller = RecordingSectionController(order: [.hidden: ids])
        controller.commitsOrders = true
        world.appState.menuBarManager.sectionController = controller
        let source = ThawBarItemSource(appState: world.appState, section: .hidden)
        let entries = items.map(ThawBarEntry.init)
        let undo = world.appState.layoutUndo

        #expect(!source.reorder(entries[0], nextTo: entries[0], after: true))
        #expect(!undo.canUndo)
        #expect(source.reorder(entries[0], nextTo: entries[2], after: true))
        undo.undo()
        #expect(controller.sectionItemOrder[.hidden] == ids)
        undo.redo()
        #expect(controller.sectionItemOrder[.hidden] == [ids[1], ids[2], ids[0]])
    }

    /// Alpha, Beta, Gamma and Delta in Hidden, with Beta and Delta in a folder.
    private func folderWorld(keepsInHidden: Bool) throws -> (world: World, items: [MenuBarItem], folder: UUID) {
        let world = World()
        let items = ["Alpha", "Beta", "Gamma", "Delta"].map(World.item)
        world.seat(items, in: .hidden)
        let group = try #require(world.appState.itemGroupManager.createGroup(name: "Duo", items: [items[1], items[3]]))
        world.appState.groupFolders.restoreFolder(group.id)
        world.appState.groupFolders.setStyle(GroupFolders.Style(image: .symbol("star"), keepsInHidden: keepsInHidden), for: group.id)
        return (world, items, group.id)
    }

    @Test("A folder kept in Hidden is listed in place of its items, whether they are in Hidden or Always Hidden")
    func listsKeptFolder() throws {
        let (world, items, folder) = try folderWorld(keepsInHidden: true)
        let source = ThawBarItemSource(appState: world.appState, section: .hidden, foldsKeptFolders: true)
        let expected = [items[0], items[2], GroupFolders.entryItem(for: folder)]
        #expect(source.entries(on: CGMainDisplayID()).map(\.item) == expected)

        world.seat([items[0], items[2]], in: .hidden)
        world.seat([items[1], items[3]], in: .alwaysHidden)
        #expect(source.entries(on: CGMainDisplayID()).map(\.item) == expected)
        let alwaysHidden = ThawBarItemSource(appState: world.appState, section: .alwaysHidden, foldsKeptFolders: true)
        #expect(alwaysHidden.entries(on: CGMainDisplayID()).map(\.item) == [items[1], items[3]])

        world.seat([], in: .alwaysHidden)
        #expect(source.entries(on: CGMainDisplayID()).count == 2, "a folder with nothing running isn't listed")
    }

    @Test("Moving a kept folder past an item counts as a move, and Layout's undo takes it back")
    func movesKeptFolder() throws {
        let (world, items, folder) = try folderWorld(keepsInHidden: true)
        let controller = RecordingSectionController(order: [.hidden: items.map(\.uniqueIdentifier)])
        world.appState.menuBarManager.sectionController = controller
        let source = ThawBarItemSource(appState: world.appState, section: .hidden, foldsKeptFolders: true)
        let entry = ThawBarEntry(item: GroupFolders.entryItem(for: folder))
        let gamma = ThawBarEntry(item: items[2])
        let undo = world.appState.layoutUndo
        undo.removeAllActions()

        #expect(source.reorder(entry, nextTo: gamma, after: false))
        #expect(source.entries(on: CGMainDisplayID()).map(\.item) == [items[0], entry.item, items[2]])
        undo.undo()
        #expect(source.entries(on: CGMainDisplayID()).map(\.item) == [items[0], items[2], entry.item])
        #expect(!source.reorder(ThawBarEntry(item: items[0]), nextTo: gamma, after: true), "no saved order took this one")
    }

    @Test("thaw:// requests and folders with a menu bar icon keep listing every item")
    func listsMembersOtherwise() throws {
        let kept = try folderWorld(keepsInHidden: true)
        let requests = ThawBarItemSource(appState: kept.world.appState, section: .hidden)
        #expect(requests.entries(on: CGMainDisplayID()).map(\.item) == kept.items)

        let shown = try folderWorld(keepsInHidden: false)
        let bar = ThawBarItemSource(appState: shown.world.appState, section: .hidden, foldsKeptFolders: true)
        #expect(bar.entries(on: CGMainDisplayID()).map(\.item) == shown.items)
    }

    @Test("A folder in Hidden opens under its icon on the open bar, and a second click closes only the folder")
    func folderHangsFromTheBar() async throws {
        let screen = try #require(NSScreen.main)
        let (world, items, folder) = try folderWorld(keepsInHidden: true)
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
        let entry = ThawBarEntry(item: GroupFolders.entryItem(for: folder))
        #expect(source.keepsBarOpen(for: entry))
        #expect(!source.keepsBarOpen(for: ThawBarEntry(item: items[0])))
        let openedWithoutBar = await source.open(entry, with: .left, on: screen.displayID)
        #expect(!openedWithoutBar, "a folder has no bar to hang from")

        bar.show(section: .hidden, on: screen)
        let iconX = screen.frame.minX + screen.frame.width * 0.4
        bar.clickedItemFrame = CGRect(x: iconX - 12, y: 0, width: 24, height: 24)
        let opened = await source.open(entry, with: .left, on: screen.displayID)
        #expect(opened)

        let hanging = try #require(bar.openFolderBar)
        #expect(bar.isVisible && bar.currentSection == .hidden && bar.presentation == .section)
        #expect(hanging.folderMemberIdentifiers == [items[1], items[3]].map(\.canonicalIdentifier))
        #expect(abs(hanging.frame.midX - iconX) < 1)
        #expect(source.isOpen(entry) && !source.isOpen(ThawBarEntry(item: items[0])))
        #expect(hanging.frame.maxY <= bar.frame.minY, "the folder is below the bar")
        #expect(bar.covers(CGPoint(x: hanging.frame.midX, y: hanging.frame.midY)), "a click on the folder isn't outside the bar")

        let closed = await source.open(entry, with: .left, on: screen.displayID)
        #expect(closed)
        #expect(bar.openFolderBar == nil && bar.isVisible)
        #expect(!source.isOpen(entry))
        #expect(world.appState.navigationState.isThawBarPresented, "closing the folder leaves the bar presented")

        let others = try #require(world.appState.itemGroupManager.createGroup(name: "Others", items: [items[0], items[2]]))
        world.appState.groupFolders.restoreFolder(others.id)
        world.appState.groupFolders.setStyle(GroupFolders.Style(keepsInHidden: true), for: others.id)
        let other = ThawBarEntry(item: GroupFolders.entryItem(for: others.id))
        _ = await source.open(entry, with: .left, on: screen.displayID)
        _ = await source.open(other, with: .left, on: screen.displayID)
        #expect(bar.openFolderBar?.folderMemberIdentifiers == others.memberIdentifiers, "another folder takes the open one's place")
        #expect(source.isOpen(other) && !source.isOpen(entry))
        bar.close()
        #expect(!hanging.isOpen && !bar.isOpen, "closing the bar closes its folder")
        #expect(!world.appState.navigationState.isThawBarPresented)
    }

    @Test("A folder's entry has its icon, name and own menu, and doesn't open once its group is gone")
    func folderEntry() async throws {
        let (world, _, folder) = try folderWorld(keepsInHidden: true)
        let source = ThawBarItemSource(appState: world.appState, section: .hidden, foldsKeptFolders: true)
        let entry = try #require(source.entries(on: CGMainDisplayID()).last)
        Defaults.store.set([entry.item.tag.title: "Duo"], forKey: GroupFolders.labelsKey)

        guard case let .icon(image) = source.picture(for: entry) else {
            Issue.record("a folder should show its symbol")
            return
        }
        #expect(image.isTemplate)
        #expect(source.name(for: entry) == "Duo")
        #expect(source.menu(for: entry)?.items.filter { !$0.isSeparatorItem }.count == 3)

        var asked: [String]?
        let row = ThawBarItemSource(appState: world.appState, section: .hidden, foldsKeptFolders: true) { members, _ in asked = members }
        #expect(await row.open(entry, with: .left, on: CGMainDisplayID()))
        #expect(asked?.isEmpty == false)
        #expect(asked == world.appState.itemGroupManager.groupSet.groups.first { $0.id == folder }?.memberIdentifiers, "a row outside the Thaw Bar opens the folder its own way")

        world.appState.itemGroupManager.ungroup(.user(folder))
        let opened = await source.open(entry, with: .left, on: CGMainDisplayID())
        #expect(!opened)
    }
}
