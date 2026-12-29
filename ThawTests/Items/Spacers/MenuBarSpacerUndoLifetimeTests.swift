//
//  MenuBarSpacerUndoLifetimeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

/// Spacer undo steps live in the undo manager, so they must not keep that manager alive themselves.
@MainActor
@Suite("Spacer undo lifetime", .serialized, .scratchDefaults)
struct MenuBarSpacerUndoLifetimeTests {
    @Test("An undo manager holding spacer steps goes away with its owner")
    func undoManagerIsReleased() throws {
        let spacers = MenuBarSpacerManager()
        weak var released: UndoManager?
        try autoreleasepool {
            let undoManager = UndoManager()
            undoManager.groupsByEvent = false
            released = undoManager
            undoManager.beginUndoGrouping()
            spacers.addSpacer(undoManager: undoManager)
            let spacer = try #require(spacers.spacers.last)
            spacers.setWidth(spacer.width + 4, for: spacer.id, undoManager: undoManager)
            undoManager.endUndoGrouping()
        }
        #expect(released == nil)
        for spacer in spacers.spacers {
            spacers.removeSpacer(id: spacer.id)
        }
    }

    @Test("Text typed right after a change of mark is a step of its own")
    func textAfterMark() throws {
        let spacers = MenuBarSpacerManager()
        spacers.addSpacer()
        let id = try #require(spacers.spacers.last?.id)
        defer { spacers.removeSpacer(id: id) }
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        func step(_ change: () -> Void) {
            undoManager.beginUndoGrouping()
            change()
            undoManager.endUndoGrouping()
        }
        step { spacers.setText("a", for: id, undoManager: undoManager) }
        step { spacers.setMark(.dot, for: id, undoManager: undoManager) }
        step { spacers.setText("ab", for: id, undoManager: undoManager) }
        undoManager.undo()
        #expect(spacers.spacers.last?.text == "a" && spacers.spacers.last?.mark == .dot)
    }
}
