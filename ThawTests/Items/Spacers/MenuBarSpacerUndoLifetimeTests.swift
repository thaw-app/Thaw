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

    @Test("Text typed right after another change is a step of its own", arguments: [true, false])
    func textAfterAnotherChange(isMark: Bool) throws {
        let spacers = MenuBarSpacerManager()
        spacers.addSpacer()
        let id = try #require(spacers.spacers.last?.id)
        defer { spacers.spacers.map(\.id).forEach { spacers.removeSpacer(id: $0) } }
        let undoManager = UndoManager()
        undoManager.groupsByEvent = false
        func step(_ change: () -> Void) {
            undoManager.beginUndoGrouping()
            change()
            undoManager.endUndoGrouping()
        }
        step { spacers.setText("a", for: id, undoManager: undoManager) }
        step {
            if isMark {
                spacers.setMark(.dot, for: id, undoManager: undoManager)
            } else {
                spacers.addSpacer(undoManager: undoManager)
            }
        }
        let count = spacers.spacers.count
        step { spacers.setText("ab", for: id, undoManager: undoManager) }
        undoManager.undo()
        let spacer = try #require(spacers.spacers.first { $0.id == id })
        #expect(spacer.text == "a" && spacers.spacers.count == count)
        #expect((spacer.mark == .dot) == isMark)
    }
}
