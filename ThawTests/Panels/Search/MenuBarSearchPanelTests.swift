//
//  MenuBarSearchPanelTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import Testing
@testable import Thaw
import ThawUI

/// The search panel's rename, lookup and escape handling, on a panel that is never shown.
@MainActor
@Suite("Search panel", .serialized, .scratchDefaults)
struct MenuBarSearchPanelTests {
    private typealias World = LayoutEditorWorld

    private func panel(_ world: World) -> MenuBarSearchPanel {
        let panel = MenuBarSearchPanel()
        panel.performSetup(with: world.appState, displayInvalidations: PassthroughSubject<Void, Never>())
        return panel
    }

    @Test("A row's selection finds its item by window, or by tag when the row knew no window")
    func cachedItemLookup() {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha])
        let panel = panel(world)

        #expect(panel.cachedItem(for: MenuBarSearchModel.ItemID(alpha))?.windowID == alpha.windowID)
        #expect(panel.cachedItem(for: MenuBarSearchModel.ItemID(tag: alpha.tag, windowID: nil))?.windowID == alpha.windowID)
        #expect(panel.cachedItem(for: MenuBarSearchModel.ItemID(tag: alpha.tag, windowID: 1)) == nil)
    }

    @Test("A panel that was never set up finds no items")
    func unsetPanelFindsNothing() {
        let alpha = World.item("Alpha")
        let panel = MenuBarSearchPanel()
        #expect(panel.cachedItem(for: MenuBarSearchModel.ItemID(alpha)) == nil)
        #expect(panel.selectedItem == nil)
        #expect(panel.canBecomeKey)
        #expect(panel.presentation == .extended)
    }

    @Test("Rename… starts a rename seeded with the item's custom name")
    func beginRenameSeedsDraft() throws {
        let world = World()
        var alpha = World.item("Alpha")
        alpha.customName = "My Alpha"
        world.seat([alpha])
        let panel = panel(world)

        panel.beginRenamingSelection()
        #expect(panel.model.renameSession == nil, "nothing is highlighted yet")

        panel.model.selection = MenuBarSearchModel.ItemID(alpha)
        #expect(panel.selectedItem?.tag == alpha.tag)
        panel.beginRenamingSelection()
        let session = try #require(panel.model.renameSession)
        #expect(session.draft == "My Alpha")
        #expect(session.targets(alpha))
        #expect(!session.targets(World.item("Beta")))
    }

    @Test("Pressing Command-E again preserves the rename draft", arguments: ["", "My Alpha"])
    func repeatedRenameShortcutPreservesDraft(savedName: String) throws {
        let world = World()
        var alpha = World.item("Alpha")
        alpha.customName = savedName.isEmpty ? nil : savedName
        world.seat([alpha])
        let panel = panel(world)
        panel.model.selection = MenuBarSearchModel.ItemID(alpha)

        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: panel.windowNumber,
            context: nil, characters: "e", charactersIgnoringModifiers: "e", isARepeat: false, keyCode: UInt16(KeyCode.e.rawValue)
        ))
        #expect(panel.handleKeyDown(event) == nil)
        #expect(try #require(panel.model.renameSession).draft == savedName)

        panel.model.renameSession?.draft = "New name in progress"
        #expect(panel.handleKeyDown(event) == nil)
        let session = try #require(panel.model.renameSession)
        #expect(session.draft == "New name in progress")
        #expect(session.targets(alpha))
        #expect((alpha.customName ?? "") == savedName)

        panel.commitRename()
        #expect(alpha.customName == "New name in progress")
    }

    @Test("Committing a rename saves the trimmed name, and an empty one removes it")
    func commitRenameSavesAndClears() {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha])
        let panel = panel(world)

        panel.model.renameSession = .init(tag: alpha.tag, windowID: alpha.windowID, draft: "  Renamed  ")
        panel.commitRename()
        #expect(panel.model.renameSession == nil)
        #expect(alpha.customName == "Renamed")

        panel.model.renameSession = .init(tag: alpha.tag, windowID: alpha.windowID, draft: "   ")
        panel.commitRename()
        #expect(alpha.customName == nil)
    }

    /// Layout renames and profile changes update defaults without necessarily replacing the item cache.
    @Test("Search refresh sees custom names changed elsewhere", arguments: [false, true])
    func refreshSeesExternalNameChange(cleared: Bool) throws {
        let world = World()
        var alpha = World.item("Alpha")
        alpha.customName = "Work meetings"
        world.seat([alpha])
        let panel = panel(world)
        let inventory = world.appState.itemManager.itemCache
        panel.model.refresh(from: inventory)
        #expect(panel.model.candidates.first?.displayName == "Work meetings")

        alpha.customName = cleared ? nil : "Music controls"
        let expectedName = MenuBarItemDisplayName.displayName(for: alpha)
        panel.model.searchText = expectedName
        panel.model.refresh(from: inventory)

        #expect(panel.model.candidates.first?.displayName == expectedName)
        let result = try #require(panel.model.results.first)
        #expect(result.id == MenuBarSearchModel.ItemID(alpha))
        #expect(result.ownerName == MenuBarItemDisplayName.subtitle(for: alpha))
    }

    @Test("Committing with no rename, or for an item that is gone, saves nothing")
    func commitRenameWithoutTarget() {
        let world = World()
        let alpha = World.item("Alpha")
        let panel = panel(world)

        panel.commitRename()
        panel.model.renameSession = .init(tag: alpha.tag, windowID: alpha.windowID, draft: "Lost")
        panel.commitRename()
        #expect(panel.model.renameSession == nil)
        #expect(alpha.customName == nil)
    }

    @Test("Escape backs out the rename, then the query, then closes the panel")
    func escapeBacksOutOneLayerAtATime() {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha])
        let panel = panel(world)
        panel.model.searchText = "Al"
        panel.model.renameSession = .init(tag: alpha.tag, windowID: alpha.windowID, draft: "")
        world.appState.navigationState.isSearchPresented = true

        panel.cancelOperation(nil)
        #expect(panel.model.renameSession == nil)
        #expect(panel.model.searchText == "Al")

        panel.cancelOperation(nil)
        #expect(panel.model.searchText.isEmpty)
        #expect(world.appState.navigationState.isSearchPresented)

        panel.cancelOperation(nil)
        #expect(!world.appState.navigationState.isSearchPresented, "the last escape closes the panel")
    }

    @Test("Closing with Remember last search on keeps the query")
    func closeKeepsRememberedQuery() {
        let world = World()
        let panel = panel(world)
        Defaults.set(true, forKey: .rememberSearchQuery)
        panel.model.searchText = "Kept"
        panel.close()
        #expect(panel.model.searchText == "Kept")

        Defaults.set(false, forKey: .rememberSearchQuery)
        panel.close()
        #expect(panel.model.searchText.isEmpty)
    }

    @Test("Section shortcuts and the actions menu need a highlighted item")
    func itemActionsNeedASelection() {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha])
        let panel = panel(world)

        panel.moveSelection(toDestinationAt: 1)
        panel.presentItemActions()
        #expect(world.appState.layoutFeedback.refusal == nil)

        // Out-of-range destinations and a move to the item's own section do nothing.
        panel.model.selection = MenuBarSearchModel.ItemID(alpha)
        panel.moveSelection(toDestinationAt: 7)
        panel.presentItemActions()
        #expect(world.appState.layoutFeedback.refusal == nil)
    }

    @Test("A row's right click gets the actions menu ⌘K opens, which keeps the panel up; none while renaming or once the item is gone")
    func rowActionsMenu() throws {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha])
        let panel = panel(world)

        let menu = try #require(panel.itemActionsMenu(for: MenuBarSearchModel.ItemID(alpha)))
        #expect(menu.items.last?.keyEquivalent == "l", "the item's actions, ending with Open Layout Settings…")
        #expect(menu.delegate === panel)
        #expect(panel.itemActionsMenu(for: MenuBarSearchModel.ItemID(tag: alpha.tag, windowID: 1)) == nil)

        panel.model.renameSession = .init(tag: alpha.tag, windowID: alpha.windowID, draft: "")
        #expect(panel.itemActionsMenu(for: MenuBarSearchModel.ItemID(alpha)) == nil)
    }

    @Test("The actions menu starts with Rename…, which renames the row in place")
    func actionsMenuRenames() throws {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha])
        let panel = panel(world)
        panel.model.selection = MenuBarSearchModel.ItemID(alpha)

        let rename = try #require(panel.itemActionsMenu(for: MenuBarSearchModel.ItemID(alpha))?.items.first as? ClosureMenuItem)
        #expect(rename.title == String(localized: "Rename…"))
        _ = rename.target?.perform(rename.action)
        #expect(panel.model.renameSession?.targets(alpha) == true)
    }

    @Test("⌘Z takes back the layout edits made while search is open, newest first, and none from before")
    func commandZUndoesSearchEdits() throws {
        let world = World()
        let panel = panel(world)
        let history = world.appState.layoutUndo
        history.groupsByEvent = false
        func edit(_ name: String) {
            history.beginUndoGrouping()
            history.registerUndo(withTarget: panel) { _ in /* Taking the step back is all the test needs. */ }
            history.setActionName(name)
            history.endUndoGrouping()
        }
        let undoKey = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: panel.windowNumber,
            context: nil, characters: "z", charactersIgnoringModifiers: "z", isARepeat: false, keyCode: UInt16(KeyCode.z.rawValue)
        ))

        edit("Before")
        world.appState.navigationState.isSearchPresented = true
        edit("First")
        edit("Second")
        #expect(panel.handleKeyDown(undoKey) == nil)
        #expect(history.undoActionName == "First")
        #expect(panel.handleKeyDown(undoKey) == nil)
        #expect(panel.handleKeyDown(undoKey) == nil)
        #expect(history.undoActionName == "Before", "an edit from before search opened stays")

        edit("Third")
        panel.close()
        world.appState.navigationState.isSearchPresented = true
        #expect(panel.handleKeyDown(undoKey) == nil)
        #expect(history.undoActionName == "Third", "closing search ends its undo")
    }

    /// Global events and another window's keys must not act on the search selection.
    @Test("Search command shortcuts only handle their own window", arguments: [false, true])
    func commandShortcutsStayInTheirWindow(otherWindow: Bool) throws {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha])
        let panel = panel(world)
        panel.model.selection = MenuBarSearchModel.ItemID(alpha)
        let other = NSWindow(contentRect: .zero, styleMask: .borderless, backing: .buffered, defer: false)
        other.isReleasedWhenClosed = false
        defer { other.close() }

        func renameKey(windowNumber: Int) throws -> NSEvent {
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: windowNumber,
                context: nil, characters: "e", charactersIgnoringModifiers: "e", isARepeat: false, keyCode: UInt16(KeyCode.e.rawValue)
            ))
        }

        let unrelated = try renameKey(windowNumber: otherWindow ? other.windowNumber : 0)
        #expect(unrelated.window !== panel)
        #expect(MenuBarSearchPanel.monitoredKey(unrelated, panel: panel) === unrelated)
        #expect(panel.model.renameSession == nil)

        let own = try renameKey(windowNumber: panel.windowNumber)
        #expect(MenuBarSearchPanel.monitoredKey(own, panel: panel) == nil)
        #expect(panel.model.renameSession?.targets(alpha) == true)
    }

    @Test("Collapsed to the field alone, Return and the item shortcuts pass through")
    func collapsedFacesDontActOnTheHiddenSelection() throws {
        let world = World()
        let alpha = World.item("Alpha")
        world.seat([alpha])
        let panel = panel(world)
        panel.presentation = .compact
        panel.model.results = [MenuBarSearchResult(item: alpha, ownerName: nil, section: nil)]
        panel.model.selectFirstRow()

        func key(_ code: KeyCode, _ flags: NSEvent.ModifierFlags = []) throws -> NSEvent {
            try #require(NSEvent.keyEvent(
                with: .keyDown,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: panel.windowNumber,
                context: nil,
                characters: "",
                charactersIgnoringModifiers: "",
                isARepeat: false,
                keyCode: UInt16(code.rawValue)
            ))
        }

        // Collapsed to just the field, no row shows, so keys that act on the
        // hidden first result pass through instead.
        #expect(!panel.showsAResultRow)
        #expect(try panel.handleKeyDown(key(.returnKey)) != nil)
        #expect(try panel.handleKeyDown(key(.e, .command)) != nil)
        #expect(try panel.handleKeyDown(key(.two, .command)) != nil)
        #expect(panel.model.renameSession == nil)

        // Typed, the list shows and the same keys act on the highlighted row.
        panel.model.searchText = "al"
        #expect(panel.showsAResultRow)
        #expect(try panel.handleKeyDown(key(.e, .command)) == nil)
        #expect(panel.model.renameSession != nil)
    }

    @Test("Return refreshes a changed query before opening a row, or refusing with none", arguments: [
        ("Clock", "Battery", true),
        ("Clock", "zzzzzzzzzz", false),
        ("zzzzzzzzzz", "Battery", true),
    ])
    func returnUsesCurrentQuery(previousQuery: String, query: String, expectsMatch: Bool) throws {
        let world = World()
        let clock = World.item("Clock"), battery = World.item("Battery")
        world.seat([clock, battery])
        let panel = panel(world)
        panel.model.searchText = previousQuery
        panel.model.refresh(from: DisplayedItemInventory.cache(appState: world.appState))
        #expect(panel.model.selectedResult?.id == (previousQuery == "Clock" ? MenuBarSearchModel.ItemID(clock) : nil))

        panel.model.searchText = query
        let event = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
            context: nil, characters: "\r", charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: UInt16(KeyCode.returnKey.rawValue)
        ))
        #expect(panel.handleKeyDown(event) == nil)
        #expect(panel.model.selectedResult?.id == (expectsMatch ? MenuBarSearchModel.ItemID(battery) : nil))
        #expect(panel.model.returnRefusal.isShown == !expectsMatch, "with no match Return is refused")
    }

    @Test("Each key rests the pointer, so a row slid under it isn't marked as hovered until it moves")
    func keysRestThePointer() throws {
        let panel = MenuBarSearchPanel()
        let key = try #require(NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
            context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0
        ))
        #expect(panel.handleKeyDown(key) === key)
        #expect(!panel.model.pointerRest.hasMoved(to: NSEvent.mouseLocation))
    }

    @Test("Collapsed to the field alone, the arrows and Tab leave the hidden selection where it is")
    func collapsedFacesDontMoveTheHiddenSelection() throws {
        let world = World()
        let alpha = World.item("Alpha"), beta = World.item("Alpha Beta")
        world.seat([alpha, beta])
        let panel = panel(world)
        panel.presentation = .compact
        panel.model.results = [alpha, beta].map { MenuBarSearchResult(item: $0, ownerName: nil, section: nil) }
        panel.model.selectFirstRow()
        let first = panel.model.selection

        func key(_ code: KeyCode) throws -> NSEvent {
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(code.rawValue)
            ))
        }

        // No row shows, so the arrows pass through to move the field's text cursor.
        #expect(!panel.showsAResultRow)
        #expect(try panel.handleKeyDown(key(.downArrow)) != nil)
        #expect(panel.model.selection == first)
        // With no section to jump to, Tab passes through to move the keyboard focus.
        #expect(try panel.handleKeyDown(key(.tab)) != nil)
        #expect(panel.model.selection == first)

        // Typed, the list shows and Down moves the highlight.
        panel.model.searchText = "al"
        #expect(panel.showsAResultRow)
        #expect(try panel.handleKeyDown(key(.downArrow)) == nil)
        #expect(panel.model.selection != first)
    }

    @Test("Tab jumps between sections, and passes through when there is only one")
    func tabJumpsOnlyBetweenSections() throws {
        let world = World()
        let alpha = World.item("Alpha"), beta = World.item("Beta")
        world.seat([alpha, beta])
        let panel = panel(world)

        func tab() throws -> NSEvent {
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: panel.windowNumber,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(KeyCode.tab.rawValue)
            ))
        }

        panel.model.results = [
            MenuBarSearchResult(item: alpha, ownerName: nil, section: "Visible"),
            MenuBarSearchResult(item: beta, ownerName: nil, section: "Hidden"),
        ]
        panel.model.selectFirstRow()
        #expect(try panel.handleKeyDown(tab()) == nil)
        #expect(panel.model.selection == MenuBarSearchModel.ItemID(beta))

        panel.model.results = [alpha, beta].map { MenuBarSearchResult(item: $0, ownerName: nil, section: "Visible") }
        #expect(try panel.handleKeyDown(tab()) != nil)
        #expect(panel.model.selection == MenuBarSearchModel.ItemID(beta))

        // The key monitor hands on the handler's answer: a taken Tab stays taken.
        panel.model.results[1] = MenuBarSearchResult(item: beta, ownerName: nil, section: "Hidden")
        panel.model.selectFirstRow()
        #expect(try MenuBarSearchPanel.monitoredKey(tab(), panel: panel) == nil)
        let event = try tab()
        #expect(MenuBarSearchPanel.monitoredKey(event, panel: nil) === event)
    }

    @Test("Tab past the last section and Shift-Tab before the first move focus to the panel's controls")
    func tabLeavesTheSectionsAtTheEnds() throws {
        let world = World()
        let alpha = World.item("Alpha"), beta = World.item("Beta")
        world.seat([alpha, beta])
        let panel = panel(world)
        func key(_ flags: NSEvent.ModifierFlags) throws -> NSEvent {
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: panel.windowNumber,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(KeyCode.tab.rawValue)
            ))
        }
        panel.model.results = [
            MenuBarSearchResult(item: alpha, ownerName: nil, section: "Visible"),
            MenuBarSearchResult(item: beta, ownerName: nil, section: "Hidden"),
        ]
        panel.model.selectFirstRow()

        #expect(try panel.handleKeyDown(key(.shift)) != nil, "nothing before the first section")
        #expect(panel.model.selection == MenuBarSearchModel.ItemID(alpha))
        #expect(try panel.handleKeyDown(key([])) == nil)
        #expect(panel.model.selection == MenuBarSearchModel.ItemID(beta))
        #expect(try panel.handleKeyDown(key([])) != nil, "nothing after the last section")
        #expect(panel.model.selection == MenuBarSearchModel.ItemID(beta))
        #expect(try panel.handleKeyDown(key(.shift)) == nil)
        #expect(panel.model.selection == MenuBarSearchModel.ItemID(alpha))
    }

    @Test("Tab and Shift-Tab move focus on from a footer button instead of jumping sections")
    func tabFromAButtonMovesFocus() throws {
        let world = World()
        let alpha = World.item("Alpha"), beta = World.item("Beta")
        world.seat([alpha, beta])
        let panel = panel(world)
        func key(_ flags: NSEvent.ModifierFlags) throws -> NSEvent {
            try #require(NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: panel.windowNumber,
                context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: UInt16(KeyCode.tab.rawValue)
            ))
        }
        panel.model.results = [
            MenuBarSearchResult(item: alpha, ownerName: nil, section: "Visible"),
            MenuBarSearchResult(item: beta, ownerName: nil, section: "Hidden"),
        ]
        panel.model.selection = MenuBarSearchModel.ItemID(beta)
        let button = NSButton(title: "Footer", target: nil, action: nil)
        panel.contentView?.addSubview(button)
        try #require(panel.makeFirstResponder(button))

        #expect(try panel.handleKeyDown(key(.shift)) != nil)
        panel.model.selection = MenuBarSearchModel.ItemID(alpha)
        #expect(try panel.handleKeyDown(key([])) != nil)
        #expect(panel.model.selection == MenuBarSearchModel.ItemID(alpha))
    }

    @Test("A rename ends when its row leaves the list")
    func renameEndsWithItsRow() {
        let world = World()
        let alpha = World.item("Clock"), beta = World.item("Battery")
        world.seat([alpha, beta])
        let panel = panel(world)
        let inventory = DisplayedItemInventory.cache(appState: world.appState)

        panel.model.renameSession = .init(tag: alpha.tag, windowID: alpha.windowID, draft: "New")
        panel.model.searchText = "clock"
        panel.model.refresh(from: inventory)
        #expect(panel.model.renameSession != nil, "the row is still listed")

        panel.model.searchText = "battery"
        panel.model.refresh(from: inventory)
        #expect(panel.model.renameSession == nil)
    }

    @Test("A section shortcut on an item macOS keeps in place explains the refusal")
    func protectedItemMoveIsExplained() throws {
        let world = World()
        let control = World.item(.visibleControlItem)
        world.seat([control])
        let panel = panel(world)
        panel.model.selection = MenuBarSearchModel.ItemID(control)
        // Checked first, so a backend that would allow it never starts a real move here.
        try #require(!MenuBarBackendProvider.current.canAssign(control, to: .hidden, experimentalSystemItemHiding: false))

        panel.moveSelection(toDestinationAt: 1)
        #expect(world.appState.layoutFeedback.refusal != nil)
    }

    @Test("A rename drops the inventory ranked by the old name, and a section shortcut is attempted")
    func renameAndMove() throws {
        let world = World()
        var alpha = World.item("Alpha")
        alpha.customName = "My Alpha"
        let control = World.item(.visibleControlItem)
        world.seat([alpha, control])
        let panel = panel(world)

        panel.model.selection = MenuBarSearchModel.ItemID(alpha)
        panel.beginRenamingSelection()
        let session = try #require(panel.model.renameSession)
        #expect(session.draft == "My Alpha")
        panel.model.renameSession?.draft = "Renamed"
        panel.model.candidates = [
            PaletteCandidate(item: alpha, displayName: "My Alpha", ownerName: "", identityKey: alpha.uniqueIdentifier),
        ]
        panel.commitRename()
        #expect(alpha.customName == "Renamed")
        #expect(!panel.model.candidates.contains { $0.displayName == "My Alpha" }, "the inventory is rebuilt with the new name")

        // A refusal shows the move was attempted rather than ignored.
        try #require(!MenuBarBackendProvider.current.canAssign(control, to: .hidden, experimentalSystemItemHiding: false))
        panel.model.selection = MenuBarSearchModel.ItemID(control)
        panel.moveSelection(toDestinationAt: 1)
        #expect(world.appState.layoutFeedback.refusal != nil)
    }

    @Test("The actions menu tracking keeps the panel up and closes it once it ends without key")
    func menuTracking() {
        let world = World()
        let panel = panel(world)
        world.appState.navigationState.isSearchPresented = true
        panel.menuWillOpen(NSMenu())
        panel.menuDidClose(NSMenu())
        #expect(!world.appState.navigationState.isSearchPresented, "a panel that is not key closes after the menu")
    }
}
