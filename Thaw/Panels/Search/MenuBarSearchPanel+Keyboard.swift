//
//  MenuBarSearchPanel+Keyboard.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawUI

extension MenuBarSearchPanel {
    /// Whether a result row shows. Compact collapsed to its field shows none, so keys that act on the
    /// highlighted row pass through.
    var showsAResultRow: Bool {
        !model.isCollapsed(in: presentation)
    }

    /// Whether an input method, such as Japanese or Chinese, is composing in the field. Its composition
    /// owns Return, the arrows and Escape, so every key passes through until it ends.
    var isComposingText: Bool {
        (firstResponder as? NSTextView)?.hasMarkedText() ?? false
    }

    /// Whether the keys drive the list: the list never takes focus, so the query field holds it
    /// while a row is highlighted.
    private var keyboardIsOnTheList: Bool {
        firstResponder === self || (firstResponder as? NSTextView)?.isFieldEditor == true
    }

    /// The one place the panel's keys are read, as in Floe: a second handler
    /// wrote a stale highlight back on held-arrow repeats. Nil when handled.
    func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        model.pointerRest.rest()
        guard !isComposingText else { return event }
        if handleListMove(event) || handleSectionJump(event) || handleReturn(event) {
            return nil
        }
        return handleCommandShortcut(event)
    }

    /// Return, or the keypad's Enter, opens the highlighted row, and with no
    /// row to open is refused while the keys drive the list. A rename keeps
    /// them, for its own field.
    private func handleReturn(_ event: NSEvent) -> Bool {
        let key = KeyCode(rawValue: Int(event.keyCode))
        guard
            event.window === self, model.renameSession == nil, showsAResultRow, key == .returnKey || key == .keypadEnter, Modifiers(nsEventFlags: event.modifierFlags).isEmpty
        else {
            return false
        }
        // The field may have changed before the view's onChange refreshes the results.
        if !model.resultsMatchQuery {
            guard let appState else { return false }
            model.refresh(from: DisplayedItemInventory.cache(appState: appState), sections: appState.searchSections)
            model.selectFirstRow()
        }
        guard let item = model.selectedResult?.item else {
            guard keyboardIsOnTheList else { return false }
            model.returnRefusal.refuse()
            AccessibilityAnnouncements.post(MenuBarSearchAnnouncement.results(model.results))
            return true
        }
        activate(item)
        return true
    }

    /// Tab moves the highlight to the next section, Shift-Tab to the previous
    /// one. Past the last section, before the first, or with only one, the key
    /// passes through and moves the keyboard focus, so the buttons stay reachable.
    /// From a focused button it always passes through.
    private func handleSectionJump(_ event: NSEvent) -> Bool {
        let modifiers = Modifiers(nsEventFlags: event.modifierFlags)
        guard
            event.window === self, model.renameSession == nil, KeyCode(rawValue: Int(event.keyCode)) == .tab, modifiers.isEmpty || modifiers == .shift, showsAResultRow, keyboardIsOnTheList,
            model.moveSelection(toSectionFromCurrentBy: modifiers == .shift ? -1 : 1, wraps: false)
        else {
            return false
        }
        announceSelection()
        return true
    }

    /// Arrows, Page Up, Page Down, Home and End, repeats included. Only the
    /// panel's own events, so the global monitor can't move it twice. With no
    /// row showing they pass through and move the field's text cursor instead.
    private func handleListMove(_ event: NSEvent) -> Bool {
        guard
            event.window === self, model.renameSession == nil, showsAResultRow, Modifiers(nsEventFlags: event.modifierFlags).isEmpty, let delta = LauncherListStep.delta(for: KeyCode(rawValue: Int(event.keyCode)))
        else {
            return false
        }
        model.moveSelection(by: delta)
        announceSelection()
        return true
    }

    /// Closes the panel and opens Settings, for ⌘, and the shortcut bar's button.
    func openSettings() {
        close()
        appState?.activate(withPolicy: appState?.userWindowActivationPolicy)
        appState?.openWindow(.settings)
    }

    /// ⌘, opens Settings, ⌘E renames, ⌘K opens the actions menu, ⌘1 to ⌘3
    /// move the item between sections, ⌘L opens its layout pane, ⌘Z undoes
    /// a layout edit made in the panel.
    private func handleCommandShortcut(_ event: NSEvent) -> NSEvent? {
        guard event.window === self, Modifiers(nsEventFlags: event.modifierFlags) == .command else {
            return event
        }
        let keyCode = KeyCode(rawValue: Int(event.keyCode))
        if keyCode == .comma {
            openSettings()
            return nil
        }
        if keyCode == .z, model.renameSession == nil {
            layoutEdits?.undo()
            return nil
        }
        // With the panel collapsed to its field, no row shows to act on.
        guard showsAResultRow else {
            return event
        }
        // Consumed during a rename too, or the field editor beeps at it.
        if keyCode == .e {
            if model.renameSession == nil {
                beginRenamingSelection()
            }
            return nil
        }
        // With no highlighted row these keys pass through.
        guard
            model.renameSession == nil, let appState, selectedItem != nil
        else {
            return event
        }
        if keyCode == .k {
            presentItemActions()
            return nil
        }
        if keyCode == .l {
            close()
            MenuBarSearchItemActions.openSettings(appState: appState)
            return nil
        }
        if let index = [KeyCode.one, .two, .three].firstIndex(of: keyCode) {
            moveSelection(toDestinationAt: index)
            return nil
        }
        return event
    }

    /// Refocusing a field selects its text, so typing would replace the query.
    /// Matched on the outer call: the inner one comes before the selection.
    override func makeFirstResponder(_ responder: NSResponder?) -> Bool {
        let accepted = super.makeFirstResponder(responder)
        if accepted, placesQueryCaretAtEnd, responder is NSTextField, let editor = firstResponder as? NSTextView, editor.isFieldEditor {
            placesQueryCaretAtEnd = false
            editor.setSelectedRange(NSRange(location: (editor.string as NSString).length, length: 0))
        }
        return accepted
    }
}
