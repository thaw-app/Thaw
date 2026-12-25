//
//  LayoutUndoShortcuts.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

/// ⌘Z and ⇧⌘Z for the layout history wherever the keyboard is in the pane.
/// Settings has no Edit menu, so without these undo needed a focused tile.
/// Typing in a field, such as a group name, undoes the typing first, as in the Layout window.
struct LayoutUndoShortcuts: ViewModifier {
    let history: any LayoutUndoHistory
    /// The layout's history changes the bar, so it waits for Edit; typing still undoes.
    @Environment(\.layoutEditPhase) private var editPhase

    func body(content: Content) -> some View {
        content.background {
            Group {
                Button("Undo") { Self.step(redo: false, typing: Self.typingUndoManager, history: Self.history(history, in: editPhase)) }
                    .keyboardShortcut("z", modifiers: .command)
                Button("Redo") { Self.step(redo: true, typing: Self.typingUndoManager, history: Self.history(history, in: editPhase)) }
                    .keyboardShortcut("z", modifiers: [.command, .shift])
            }
            .hidden()
            .accessibilityHidden(true)
        }
    }

    /// The key window's undo manager while a text field there is being edited.
    private static var typingUndoManager: UndoManager? {
        let window = NSApp.keyWindow
        return LayoutDashboardKeys.isEditingText(window?.firstResponder) ? window?.undoManager : nil
    }

    /// Nil while the bars take no edits.
    static func history(_ history: any LayoutUndoHistory, in phase: LayoutEditPhase) -> (any LayoutUndoHistory)? {
        phase.allowsArranging ? history : nil
    }

    /// Typing first while it has a step to take.
    static func step(redo: Bool, typing: UndoManager?, history: (any LayoutUndoHistory)?) {
        let manager: (any LayoutUndoHistory)? = if let typing, redo ? typing.canRedo : typing.canUndo { typing } else { history }
        guard let manager else { return }
        if redo {
            manager.redo()
        } else {
            manager.undo()
        }
    }
}
