//
//  LayoutUndoShortcutsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// ⌘Z on the Layout settings page while a group name is being typed.
@MainActor
@Suite("Layout settings undo shortcuts")
struct LayoutUndoShortcutsTests {
    /// An undo manager with one step that records which manager ran it, in either direction.
    private static func manager(named name: String, log: Log) -> UndoManager {
        let manager = UndoManager()
        manager.groupsByEvent = false
        manager.beginUndoGrouping()
        register(name, on: manager, log: log)
        manager.endUndoGrouping()
        return manager
    }

    /// Each run registers itself again, so an undone step can be redone.
    private static func register(_ name: String, on manager: UndoManager, log: Log) {
        manager.registerUndo(withTarget: log) { [weak manager] log in
            log.entries.append(name)
            if let manager {
                register(name, on: manager, log: log)
            }
        }
    }

    private final class Log {
        var entries: [String] = []
    }

    @Test("Typing with a step to undo undoes the typing and leaves the layout alone")
    func typingUndoesFirst() {
        let log = Log()
        let typing = Self.manager(named: "typing", log: log)
        let history = Self.manager(named: "layout", log: log)

        LayoutUndoShortcuts.step(redo: false, typing: typing, history: history)

        #expect(log.entries == ["typing"])
        #expect(history.canUndo)
    }

    @Test("Without typing, or once the typing has nothing left, ⌘Z undoes the layout")
    func historyOtherwise() {
        let log = Log()
        let history = Self.manager(named: "layout", log: log)
        LayoutUndoShortcuts.step(redo: false, typing: nil, history: history)
        #expect(log.entries == ["layout"])

        // Typing whose only step was already undone has nothing left to undo.
        let usedTyping = Self.manager(named: "typing", log: log)
        usedTyping.undo()
        let secondHistory = Self.manager(named: "layout again", log: log)
        LayoutUndoShortcuts.step(redo: false, typing: usedTyping, history: secondHistory)
        #expect(log.entries == ["layout", "typing", "layout again"])
    }

    @Test("⇧⌘Z redoes the typing before the layout")
    func redoFollowsTheSameOrder() {
        let log = Log()
        let typing = Self.manager(named: "typing", log: log)
        let history = Self.manager(named: "layout", log: log)
        typing.undo()
        history.undo()
        log.entries.removeAll()

        LayoutUndoShortcuts.step(redo: true, typing: typing, history: history)

        #expect(log.entries == ["typing"])
        #expect(history.canRedo)
    }
}
