//
//  LayoutUndoState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Foundation
import Observation

/// A history whose steps can be undone and redone.
@MainActor
protocol LayoutUndoHistory: AnyObject {
    var canUndo: Bool { get }
    var canRedo: Bool { get }
    func undo()
    func redo()
}

extension UndoManager: LayoutUndoHistory {}

/// What the layout history can undo and redo, as values the settings process can be sent.
/// The steps stay in the app, since each one changes the menu bar.
nonisolated struct LayoutHistory: Codable, Equatable {
    /// The latest step, when it removed something the Layout page offers to put back.
    struct Removal: Codable, Equatable {
        /// Counts the steps, so removing the same thing twice still reads as new.
        var step: Int
        var message: LocalizedStringResource
    }

    var canUndo = false
    var canRedo = false
    var undoTitle = ""
    var redoTitle = ""
    var removal: Removal?
}

/// Keeps a LayoutHistory current with the layout's undo manager.
/// UndoManager isn't observable, so this follows its notifications.
@MainActor
@Observable
final class LayoutUndoState: LayoutUndoHistory {
    private(set) var history = LayoutHistory()

    var canUndo: Bool {
        history.canUndo
    }

    var canRedo: Bool {
        history.canRedo
    }

    var undoTitle: String {
        history.undoTitle
    }

    var redoTitle: String {
        history.redoTitle
    }

    /// Set in the settings process, where history is the app's, which has the steps.
    @ObservationIgnored var remote: LayoutRemote?
    @ObservationIgnored let undoManager: UndoManager
    @ObservationIgnored private var cancellables = Set<AnyCancellable>()
    @ObservationIgnored private var steps = 0

    init(undoManager: UndoManager = UndoManager()) {
        self.undoManager = undoManager
        // Not the checkpoint notification: reading canRedo posts it, so refreshing on it loops.
        let names: [Notification.Name] = [
            .NSUndoManagerDidCloseUndoGroup, .NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange,
        ]
        for name in names {
            NotificationCenter.default.publisher(for: name, object: undoManager)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in self?.refresh() }
                .store(in: &cancellables)
        }
        // Read as it is posted, while isUndoing and isRedoing still describe the step that closed.
        NotificationCenter.default.publisher(for: .NSUndoManagerDidCloseUndoGroup, object: undoManager)
            .sink { [weak self] _ in self?.noteStep() }
            .store(in: &cancellables)
        refresh()
    }

    /// In the settings process, shows what the app can undo and redo.
    func mirror(_ latest: LayoutHistory) {
        if history != latest {
            history = latest
        }
    }

    private func noteStep() {
        guard remote == nil else { return }
        steps += 1
        let removal = LayoutRemovalNotice.message(in: undoManager).map { LayoutHistory.Removal(step: steps, message: $0) }
        if history.removal != removal {
            history.removal = removal
        }
    }

    /// How many times the state was read from the history; tests use it to catch a feedback loop.
    @ObservationIgnored private(set) var refreshCount = 0

    func refresh() {
        guard remote == nil else { return }
        refreshCount += 1
        var current = history
        current.canUndo = undoManager.canUndo
        current.canRedo = undoManager.canRedo
        current.undoTitle = undoManager.undoMenuItemTitle
        current.redoTitle = undoManager.redoMenuItemTitle
        // Unchanged values aren't written, so they don't redraw the toolbar.
        if history != current {
            history = current
        }
    }

    /// Forgets every step, and with them the offer to put back the last removal.
    /// UndoManager posts nothing when it is emptied, so clearing it directly leaves Undo and Redo enabled.
    func removeAllActions() {
        undoManager.removeAllActions()
        if history.removal != nil {
            history.removal = nil
        }
        refresh()
    }

    func undo() {
        if let remote {
            remote.send(.undo(removal: nil))
            return
        }
        guard undoManager.canUndo else { return }
        undoManager.undo()
        refresh()
    }

    /// Puts back what removal took away. The app checks that no other step came after it.
    func undo(_ removal: LayoutHistory.Removal) {
        if let remote {
            remote.send(.undo(removal: removal.step))
        } else {
            undo()
        }
    }

    func redo() {
        if let remote {
            remote.send(.redo)
            return
        }
        guard undoManager.canRedo else { return }
        undoManager.redo()
        refresh()
    }
}

extension AppState {
    /// Where every layout edit registers the step that takes it back.
    var layoutUndo: UndoManager {
        layoutHistory.undoManager
    }
}
