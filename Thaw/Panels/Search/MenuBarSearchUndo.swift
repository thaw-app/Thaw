//
//  MenuBarSearchUndo.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Foundation

/// The layout edits made while search is open, which ⌘Z takes back newest first. As in the icon pane, an edit from
/// before search opened is left alone.
@MainActor
final class MenuBarSearchUndo {
    private let history: UndoManager
    private let isOpen: () -> Bool
    private var edits = 0
    private var subscription: AnyCancellable?

    init(history: UndoManager, isOpen: @escaping () -> Bool) {
        self.history = history
        self.isOpen = isOpen
        // Read as it is posted, while groupingLevel and isUndoing still describe the group that closed.
        subscription = NotificationCenter.default.publisher(for: .NSUndoManagerDidCloseUndoGroup, object: history)
            .sink { [weak self] _ in self?.noteEdit() }
    }

    /// Only a whole step counts: a group nested in another closes inside it. An undo or redo leaves the step that
    /// reverses it, which is no new edit.
    private func noteEdit() {
        guard isOpen(), history.groupingLevel == 0, !history.isUndoing, !history.isRedoing else { return }
        edits += 1
    }

    /// Takes back the newest edit made while search was open, if one is left.
    func undo() {
        guard edits > 0, history.canUndo else { return }
        edits -= 1
        history.undo()
    }

    /// For search closing. Its edits stay in the layout history, for Layout's own undo.
    func reset() {
        edits = 0
    }
}
