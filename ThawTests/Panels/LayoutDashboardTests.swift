//
//  LayoutDashboardTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import Foundation
import SwiftUI
import Testing
@testable import Thaw

@MainActor
@Suite("Layout window", .serialized, .scratchDefaults)
struct LayoutDashboardTests {
    private static func target(
        display: String = "D1",
        id: CGDirectDisplayID = 1,
        space: String? = "S13",
        name: String = "Studio Display",
        spaceName: String? = "Desktop 13"
    ) -> LayoutEditTarget {
        LayoutEditTarget(displayUUID: display, displayID: id, spaceKey: space, displayName: name, spaceName: spaceName)
    }

    // MARK: Pinning

    @Test("The bar the window opened on stays editable, and its names refresh")
    func sameTargetEditable() {
        var pin = LayoutTargetPin(Self.target())
        pin.observe(Self.target(name: "Studio Display (2)"))
        #expect(pin.isEditable)
        #expect(pin.pinned.displayName == "Studio Display (2)")
    }

    @Test("Another Space or another display makes the bars read-only, naming where you are")
    func elsewhereReadOnly() {
        var pin = LayoutTargetPin(Self.target())
        let otherSpace = Self.target(space: "S2", spaceName: "Desktop 2")
        pin.observe(otherSpace)
        #expect(!pin.isEditable)
        #expect(pin.state == .elsewhere(current: otherSpace))
        #expect(pin.pinned.spaceKey == "S13", "the target never moves on its own")

        var displays = LayoutTargetPin(Self.target())
        displays.observe(Self.target(display: "D2", id: 2, name: "Built-in Display"))
        #expect(!displays.isEditable)

        pin.observe(Self.target())
        #expect(pin.isEditable, "switching back edits again")
    }

    @Test("A Space the window server hasn't listed doesn't block editing")
    func unlistedSpace() {
        var pin = LayoutTargetPin(Self.target(space: nil, spaceName: nil))
        pin.observe(Self.target())
        #expect(pin.isEditable)
        #expect(pin.pinned.spaceKey == "S13", "the target learns its Space once listed")
    }

    @Test("A display ID is compared only when a UUID is missing")
    func displayIdentity() {
        #expect(Self.target(display: "D1", id: 1).isSameBar(as: Self.target(display: "D1", id: 7)))
        let noUUID = LayoutEditTarget(displayUUID: nil, displayID: 1, spaceKey: "S13", displayName: "A", spaceName: nil)
        #expect(noUUID.isSameBar(as: Self.target(id: 1)))
        #expect(!noUUID.isSameBar(as: Self.target(id: 2)))
    }

    @Test("Retargeting edits the bar you're on")
    func retarget() {
        var pin = LayoutTargetPin(Self.target())
        pin.observe(Self.target(space: "S2", spaceName: "Desktop 2"))
        pin.retargetToCurrent()
        #expect(pin.isEditable)
        #expect(pin.pinned.spaceName == "Desktop 2")
    }

    @Test("The model follows each Space or display change it is sent")
    func modelFollowsChanges() async {
        var current = Self.target()
        let changes = PassthroughSubject<Void, Never>()
        let model = LayoutDashboardModel(readTarget: { current }, changes: changes)
        #expect(model.pin.isEditable)
        current = Self.target(space: "S2", spaceName: "Desktop 2")
        changes.send()
        await waitUntil { !model.pin.isEditable }
        #expect(!model.pin.isEditable)
        model.retargetToCurrent()
        #expect(model.pin.isEditable)
    }

    // MARK: Text

    @Test("The banner names Spaces when they differ, and displays otherwise")
    func bannerText() {
        let pinned = Self.target()
        #expect(LayoutDashboardText.elsewhere(pinned: pinned, current: Self.target(space: "S2", spaceName: "Desktop 2"))
            == "You're on Desktop 2. Switch back to Desktop 13, or edit this one instead.")
        #expect(LayoutDashboardText.elsewhere(pinned: pinned, current: Self.target(display: "D2", id: 2, space: "S13", name: "Built-in Display"))
            == "You're on Built-in Display. Switch back to Studio Display, or edit this one instead.")
        #expect(LayoutDashboardText.target(pinned) == "Desktop 13, Studio Display")
        #expect(LayoutDashboardText.target(Self.target(spaceName: nil)) == "Studio Display")
        #expect(LayoutDashboardText.title(profileName: "Work") == "Editing Work")
        #expect(LayoutDashboardText.title(profileName: nil) == "Editing the current layout")
    }

    // MARK: Migration

    @Test("The stored values of retired options are removed, harmlessly again, and nothing else")
    func removesRetiredFlags() throws {
        let suiteName = ScratchDefaults.name("LayoutDashboardTests")
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { ScratchDefaults.remove(suiteName) }
        let retired = [MigrationManager.reorderEditorFlagKey, MigrationManager.showClickedItemsOptionKey, MigrationManager.statusMenuPanelOptionKey]
        retired.forEach { defaults.set(true, forKey: $0) }
        defaults.set(true, forKey: "RememberSearchQuery")
        for _ in 0 ..< 2 {
            MigrationManager().removeReorderEditorFlag(from: defaults)
            MigrationManager().removeShowClickedItemsOption(from: defaults)
            MigrationManager().removeStatusMenuPanelOption(from: defaults)
            for key in retired {
                #expect(defaults.persistentDomain(forName: suiteName)?[key] == nil)
            }
        }
        #expect(defaults.bool(forKey: "RememberSearchQuery"))
    }

    // MARK: Window

    @Test("A toggle closes only a window that was in front before it: one a link's sender just raised counts as behind")
    func inFront() {
        #expect(LayoutDashboardWindow.isInFront(isKey: true, activeFor: .seconds(5)))
        #expect(!LayoutDashboardWindow.isInFront(isKey: true, activeFor: .milliseconds(50)))
        #expect(!LayoutDashboardWindow.isInFront(isKey: false, activeFor: .seconds(5)))
    }

    @Test("The shortcut opens the Layout window, and closing it ends the presentation")
    func shortcutOpensWindow() {
        let world = LayoutEditorWorld()
        let panel = MenuBarLayoutEditorPanel()
        panel.performSetup(with: world.appState, displayInvalidations: PassthroughSubject<Void, Never>())
        world.appState.menuBarManager.layoutEditorPanelIfCreated = panel
        HotkeyAction.toggleLayoutWindow.perform(appState: world.appState)
        #expect(panel.isShown)
        #expect(world.appState.navigationState.isLayoutEditorPresented)
        panel.close()
        #expect(!panel.isShown)
        #expect(!world.appState.navigationState.isLayoutEditorPresented)
    }

    @Test("A menu bar that hides automatically gets the notice in place of the bars and the list")
    func autoHiddenMenuBar() throws {
        func pixels(seating items: [MenuBarItem], menuBarHides: Bool) throws -> Data {
            let world = LayoutEditorWorld()
            world.seat(items)
            world.appState.menuBarManager.isMenuBarHiddenBySystemUserDefaults = menuBarHides
            return try world.dashboard().host.cachedPixels()
        }
        let alpha = [LayoutEditorWorld.item("Alpha")]
        let notice = try pixels(seating: alpha, menuBarHides: true)
        #expect(try pixels(seating: [], menuBarHides: true) == notice, "the notice lists no items")
        #expect(try pixels(seating: alpha, menuBarHides: false) != notice)
    }
}

@MainActor
@Suite("Layout window undo")
struct LayoutDashboardUndoTests {
    @Test("Reading the history doesn't make the state read it again, so an idle window stays idle")
    func noFeedbackLoop() async throws {
        let state = LayoutUndoState(undoManager: UndoManager())
        try await Task.sleep(for: .milliseconds(300))
        #expect(state.refreshCount < 5, "refreshed \(state.refreshCount) times while idle")
    }

    @Test("The toolbar follows the layout history: enabled with a step, named after it, and undo then redo work")
    func followsTheHistory() {
        let history = UndoManager()
        history.groupsByEvent = false
        let state = LayoutUndoState(undoManager: history)
        #expect(!state.canUndo)
        #expect(!state.canRedo)

        let box = UndoBox(history: history)
        history.beginUndoGrouping()
        box.set(1)
        history.endUndoGrouping()
        state.refresh()
        #expect(state.canUndo)
        #expect(state.undoTitle == history.undoMenuItemTitle)

        state.undo()
        #expect(box.value == 0)
        #expect(state.canRedo)
        #expect(!state.canUndo)

        state.redo()
        #expect(box.value == 1)
    }

    @Test("Only the step that just removed something is offered back, and each removal reads as new")
    func removals() throws {
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        let state = LayoutUndoState(undoManager: undoManager)
        let box = UndoBox(history: undoManager)
        func step(removing message: LocalizedStringResource? = nil) {
            undoManager.beginUndoGrouping()
            box.set(box.value + 1)
            if let message {
                LayoutRemovalNotice.mark(message, on: undoManager)
            }
            undoManager.endUndoGrouping()
        }

        step(removing: "Spacer removed")
        let first = try #require(state.history.removal)
        #expect(first.message == "Spacer removed")
        step(removing: "Spacer removed")
        #expect(state.history.removal?.message == first.message)
        #expect(state.history.removal != first)

        state.refresh()
        let sent = try JSONDecoder().decode(LayoutHistory.self, from: JSONEncoder().encode(state.history))
        #expect(sent == state.history)

        step()
        #expect(state.history.removal == nil)
        state.undo()
        #expect(state.history.removal == nil, "undoing back to a removal is no new removal")
    }

    @Test("Clearing the history turns off Undo and Redo and withdraws the offer to put a removal back")
    func clearing() {
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        let state = LayoutUndoState(undoManager: undoManager)
        let box = UndoBox(history: undoManager)
        for value in 1 ... 2 {
            undoManager.beginUndoGrouping()
            box.set(value)
            LayoutRemovalNotice.mark("Spacer removed", on: undoManager)
            undoManager.endUndoGrouping()
        }
        #expect(state.history.removal != nil)
        state.undo()
        #expect(state.canUndo)
        #expect(state.canRedo)

        undoManager.beginUndoGrouping()
        box.set(3)
        LayoutRemovalNotice.mark("Spacer removed", on: undoManager)
        undoManager.endUndoGrouping()
        #expect(state.history.removal != nil)

        state.removeAllActions()
        #expect(!state.canUndo)
        #expect(!state.canRedo)
        #expect(state.history.removal == nil)
    }
}

/// A value whose every change registers its inverse, as layout edits do, so redo has something to run.
@MainActor
private final class UndoBox {
    private(set) var value = 0
    let history: UndoManager

    init(history: UndoManager) {
        self.history = history
    }

    func set(_ new: Int) {
        let old = value
        value = new
        history.registerUndo(withTarget: self) { box in
            MainActor.assumeIsolated { box.set(old) }
        }
        history.setActionName("Move Item")
    }
}
