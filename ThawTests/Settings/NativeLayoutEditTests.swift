//
//  NativeLayoutEditTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@MainActor
@Suite("The Native Layout edit gives the overflow hold back")
struct NativeLayoutEditTests {
    @Test("Edit takes the hold, leaving the pane gives it back once, and a second end does nothing")
    func acquireDisappearRelease() {
        let hold = OverflowArrangingHold()
        var passes = 0
        hold.configure { passes += 1 }
        let edit = NativeLayoutEdit()

        edit.begin(hold: hold)
        #expect(edit.isEditing)
        #expect(hold.holders == 1)
        // A second press while editing takes no second share.
        edit.begin(hold: hold)
        #expect(hold.holders == 1)

        // The pane disappears.
        edit.end()
        #expect(!edit.isEditing)
        #expect(!hold.isHeld)
        #expect(passes == 1)

        edit.end()
        #expect(hold.holders == 0)
        #expect(passes == 1)
    }

    @Test("An edit torn down with its view still gives the hold back")
    func teardownReleases() {
        let hold = OverflowArrangingHold()
        var passes = 0
        hold.configure { passes += 1 }
        do {
            let edit = NativeLayoutEdit()
            edit.begin(hold: hold)
            #expect(hold.isHeld)
        }
        #expect(!hold.isHeld)
        #expect(passes == 1)
    }

    @Test("Another surface's share outlives this one's release")
    func sharesAreIndependent() {
        let hold = OverflowArrangingHold()
        let pane = NativeLayoutEdit()
        let window = NativeLayoutEdit()
        pane.begin(hold: hold)
        window.begin(hold: hold)
        pane.end()
        pane.end()
        #expect(hold.isHeld)
        window.end()
        #expect(!hold.isHeld)
    }

    @Test("While editing, Layout warns neither that the bar is out of room nor that macOS leaves items off")
    func editingSuppressesRoomWarnings() {
        var state = LayoutWarningState()
        state.shortfall = BarShortfall(isOutOfRoom: true, namesNotDrawn: ["cpu"], hiddenByMacOS: [.init(name: "cpu", place: .ordinary)])
        #expect(state.banner(hasItemsOutOfReach: false, hasScreenRecording: true) == .outOfRoom)
        #expect(state.barsAreOutOfRoom)

        state.isEditingNativeLayout = true
        #expect(state.banner(hasItemsOutOfReach: false, hasScreenRecording: true) == nil)
        #expect(!state.barsAreOutOfRoom)
        // Warnings about something else still show.
        #expect(state.banner(hasItemsOutOfReach: true, hasScreenRecording: true) == .outOfReach)
        state.isDeniedBySystem = true
        #expect(state.banner(hasItemsOutOfReach: false, hasScreenRecording: true) == .deniedBySystem)

        state.isEditingNativeLayout = false
        state.isDeniedBySystem = false
        #expect(state.banner(hasItemsOutOfReach: false, hasScreenRecording: true) == .outOfRoom)
    }

    @Test("Standard hiding arranges freely; Native hiding arranges only while editing")
    func editPhaseFollowsMethodAndEdit() {
        #expect(LayoutEditPhase(usesNativeHiding: false, isEditing: false) == .free)
        #expect(LayoutEditPhase(usesNativeHiding: false, isEditing: true) == .free)
        #expect(LayoutEditPhase(usesNativeHiding: true, isEditing: false) == .locked)
        #expect(LayoutEditPhase(usesNativeHiding: true, isEditing: true) == .editing)
        #expect(LayoutEditPhase.free.allowsArranging)
        #expect(!LayoutEditPhase.locked.allowsArranging)
        #expect(LayoutEditPhase.editing.allowsArranging)
    }

    @Test("Under Native hiding the layout's undo waits for Edit; typing still undoes")
    func undoWaitsForEdit() {
        let history = UndoManager()
        #expect(LayoutUndoShortcuts.history(history, in: .free) === history)
        #expect(LayoutUndoShortcuts.history(history, in: .editing) === history)
        #expect(LayoutUndoShortcuts.history(history, in: .locked) == nil)

        var undone = 0
        history.registerUndo(withTarget: history) { _ in undone += 1 }
        LayoutUndoShortcuts.step(redo: false, typing: nil, history: LayoutUndoShortcuts.history(history, in: .locked))
        #expect(undone == 0)
        LayoutUndoShortcuts.step(redo: false, typing: nil, history: LayoutUndoShortcuts.history(history, in: .editing))
        #expect(undone == 1)
    }

    @Test("While editing, Visible's heading never says the bar is full or that items don't fit")
    func noRoomWarningWhileEditing() {
        #expect(LayoutEditPhase.editing.shownRoom(.overflowing) == nil)
        #expect(LayoutEditPhase.editing.shownRoom(.full) == nil)
        #expect(LayoutEditPhase.editing.shownRoom(.roomFor(3)) == .roomFor(3))
        #expect(LayoutEditPhase.locked.shownRoom(.overflowing) == .overflowing)
        #expect(LayoutEditPhase.free.shownRoom(.full) == .full)
    }

    @Test("The Layout window arranges under Native hiding only while editing, and retargeting ends the edit")
    func windowFollowsTheEdit() {
        let target = LayoutEditTarget(displayUUID: "D1", displayID: 1, spaceKey: "S1", displayName: "Display", spaceName: nil)
        let model = LayoutDashboardModel(readTarget: { target })
        #expect(model.canArrange(usesNativeHiding: false))
        #expect(!model.canArrange(usesNativeHiding: true))

        let hold = OverflowArrangingHold()
        hold.configure { /* No pass to run in this test. */ }
        model.nativeEdit.begin(hold: hold)
        #expect(model.canArrange(usesNativeHiding: true))

        model.retargetToCurrent()
        #expect(!model.nativeEdit.isEditing)
        #expect(!hold.isHeld)
        #expect(!model.canArrange(usesNativeHiding: true))
    }

    @Test("Moving to another Space or display ends the Layout window's edit and gives the hold back")
    func leavingTheBarEndsTheEdit() {
        var current = LayoutEditTarget(displayUUID: "D1", displayID: 1, spaceKey: "S1", displayName: "Display", spaceName: nil)
        let model = LayoutDashboardModel(readTarget: { current })
        let hold = OverflowArrangingHold()
        hold.configure { /* No pass to run in this test. */ }
        model.nativeEdit.begin(hold: hold)
        current.spaceName = "Desktop 1"
        model.refresh()
        #expect(model.nativeEdit.isEditing, "a renamed Space is the same bar")
        #expect(hold.isHeld)

        current.spaceKey = "S2"
        model.refresh()
        #expect(!model.nativeEdit.isEditing)
        #expect(!hold.isHeld)
    }
}
