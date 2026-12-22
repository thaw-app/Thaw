//
//  LayoutRemovalNotice.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// What the layout history's latest step removed, kept on that step so the offer to undo it can never undo another.
enum LayoutRemovalNotice {
    private static let key = UndoManager.UserInfoKey(rawValue: "\(Constants.bundleIdentifier).layoutRemoval")

    /// Marks the step just registered as a removal.
    static func mark(_ message: LocalizedStringResource, on undoManager: UndoManager?) {
        undoManager?.setActionUserInfoValue(message, forKey: key)
    }

    /// The message to offer undo with, or nil when the latest step removed nothing or came from undo or redo.
    static func message(in undoManager: UndoManager) -> LocalizedStringResource? {
        guard !undoManager.isUndoing, !undoManager.isRedoing, undoManager.canUndo else { return nil }
        return undoManager.undoActionUserInfoValue(forKey: key) as? LocalizedStringResource
    }
}

/// Offers Undo at the bottom of the Layout page after a spacer or group is removed there.
struct LayoutRemovalUndoBar: ViewModifier {
    let undoManager: UndoManager

    @State private var notice: ThawUndoNotice?

    func body(content: Content) -> some View {
        content
            .thawUndoBar($notice, undoTitle: "Undo")
            .onReceive(NotificationCenter.default.publisher(for: .NSUndoManagerDidCloseUndoGroup, object: undoManager)) { _ in
                notice = LayoutRemovalNotice.message(in: undoManager).map { message in
                    ThawUndoNotice(message: message) { [weak undoManager] in undoManager?.undo() }
                }
            }
    }
}
