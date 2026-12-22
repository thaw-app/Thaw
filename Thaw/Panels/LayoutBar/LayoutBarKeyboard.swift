//
//  LayoutBarKeyboard.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawUI

/// Keyboard moves share the drop/sort order-commit path and mirror VoiceOver custom actions.
@MainActor
enum LayoutBarKeyboard {
    // MARK: Key handling

    /// Returns whether the key was consumed; callers pass unhandled keys to super to preserve AppKit behavior.
    static func handleKeyDown(_ event: NSEvent, in view: LayoutBarItemView) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let key = KeyCode(rawValue: Int(event.keyCode))
        let command = flags.contains(.command)
        let option = flags.contains(.option)
        let shift = flags.contains(.shift)
        let control = flags.contains(.control)

        if !command, !option, !control, key == .space || key == .returnKey {
            view.activateFromKeyboard()
            return true
        }
        if (key == .f10 && shift && !command && !option && !control)
            || (key == .returnKey && control && !command && !option && !shift)
        {
            view.showMenuFromKeyboard()
            return true
        }
        if key == .tab, !command, !control {
            if shift {
                view.window?.selectPreviousKeyView(nil)
            } else {
                view.window?.selectNextKeyView(nil)
            }
            return true
        }
        if command, !option, !control {
            return handleCommandKey(key, shift: shift, in: view)
        }
        if option, !command, !control {
            if key == .leftArrow {
                moveWithinSection(view, direction: .left)
                return true
            }
            if key == .rightArrow {
                moveWithinSection(view, direction: .right)
                return true
            }
            if key == .upArrow {
                moveAcrossSection(view, direction: .up)
                return true
            }
            if key == .downArrow {
                moveAcrossSection(view, direction: .down)
                return true
            }
        }
        if !command, !option, !control {
            if key == .leftArrow {
                moveFocus(view, direction: .left)
                return true
            }
            if key == .rightArrow {
                moveFocus(view, direction: .right)
                return true
            }
            if key == .upArrow {
                moveFocusAcrossSections(view, direction: .up)
                return true
            }
            if key == .downArrow {
                moveFocusAcrossSections(view, direction: .down)
                return true
            }
            if key == .home {
                moveFocusToEdge(view, first: true)
                return true
            }
            if key == .end {
                moveFocusToEdge(view, first: false)
                return true
            }
        }
        return false
    }

    /// Separate from keyDown because AppKit may deliver command keys through performKeyEquivalent.
    static func handleKeyEquivalent(_ event: NSEvent, in view: LayoutBarItemView) -> Bool {
        // Key equivalents reach the whole hierarchy; only the focused item may consume them.
        // Otherwise this would steal text fields' command-Z and command-arrow bindings.
        guard let window = view.window, window.firstResponder === view else { return false }
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        guard flags.contains(.command), !flags.contains(.option), !flags.contains(.control) else {
            return false
        }
        let key = KeyCode(rawValue: Int(event.keyCode))
        return handleCommandKey(key, shift: flags.contains(.shift), in: view)
    }

    private static func handleCommandKey(_ key: KeyCode, shift: Bool, in view: LayoutBarItemView) -> Bool {
        // Editor and Settings windows have no Undo menu item; route command-Z to the layout history.
        if key == .z {
            guard let undoManager = (view.superview as? LayoutBarContainer)?.appState?.layoutUndo else { return false }
            if shift {
                undoManager.redo()
            } else {
                undoManager.undo()
            }
            return true
        }
        if key == .leftArrow {
            moveFocusToEdge(view, first: true)
            return true
        }
        if key == .rightArrow {
            moveFocusToEdge(view, first: false)
            return true
        }
        if key == .one {
            moveToSectionNumber(1, in: view)
            return true
        }
        if key == .two {
            moveToSectionNumber(2, in: view)
            return true
        }
        if key == .three {
            moveToSectionNumber(3, in: view)
            return true
        }
        return false
    }

    // MARK: Focus navigation

    private static func moveFocus(_ view: LayoutBarItemView, direction: MoveDirection) {
        guard let container = view.superview as? LayoutBarContainer else { return }
        let itemViews = container.arrangedViews.compactMap { $0 as? LayoutBarItemView }
        guard let index = itemViews.firstIndex(where: { $0 === view }) else { return }
        let target = direction == .left ? index - 1 : index + 1
        guard itemViews.indices.contains(target) else { return }
        focus(itemViews[target], in: view.window)
    }

    private static func moveFocusToEdge(_ view: LayoutBarItemView, first: Bool) {
        guard let container = view.superview as? LayoutBarContainer else { return }
        let itemViews = container.arrangedViews.compactMap { $0 as? LayoutBarItemView }
        guard let target = first ? itemViews.first : itemViews.last else { return }
        focus(target, in: view.window)
    }

    /// Match horizontal position in the adjacent section to keep glyphs aligned.
    /// Separate view trees share only a window, so frames determine vertical order.
    private static func moveFocusAcrossSections(_ view: LayoutBarItemView, direction: MoveDirection) {
        guard let window = view.window,
              let container = view.superview as? LayoutBarContainer
        else {
            return
        }
        let currentMidY = container.convert(container.bounds, to: nil).midY
        let candidates = containers(in: window).filter { other in
            guard other !== container else { return false }
            let midY = other.convert(other.bounds, to: nil).midY
            return direction == .up ? midY > currentMidY : midY < currentMidY
        }
        guard let targetContainer = candidates.min(by: {
            verticalDistance(inWindow: $0, from: currentMidY) < verticalDistance(inWindow: $1, from: currentMidY)
        }) else {
            return
        }
        let currentX = view.convert(view.bounds, to: nil).midX
        let targetViews = targetContainer.arrangedViews.compactMap { $0 as? LayoutBarItemView }
        guard let target = targetViews.min(by: {
            horizontalDistance(inWindow: $0, from: currentX) < horizontalDistance(inWindow: $1, from: currentX)
        }) else {
            return
        }
        focus(target, in: window)
    }

    private static func horizontalDistance(inWindow view: NSView, from x: CGFloat) -> CGFloat {
        abs(view.convert(view.bounds, to: nil).midX - x)
    }

    private static func verticalDistance(inWindow view: NSView, from y: CGFloat) -> CGFloat {
        abs(view.convert(view.bounds, to: nil).midY - y)
    }

    private static func focus(_ view: LayoutBarItemView, in window: NSWindow?) {
        guard let window else { return }
        _ = window.makeFirstResponder(view)
        view.scrollToVisible(view.bounds)
    }
}

// MARK: - LayoutBarItemView keyboard surface

extension LayoutBarItemView {
    /// Even immovable items join the key view loop for inspection and announcements.
    override var acceptsFirstResponder: Bool {
        true
    }

    override var canBecomeKeyView: Bool {
        true
    }

    override func keyDown(with event: NSEvent) {
        if LayoutBarKeyboard.handleKeyDown(event, in: self) {
            return
        }
        super.keyDown(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if LayoutBarKeyboard.handleKeyEquivalent(event, in: self) {
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    /// Use tile bounds so the standard focus ring hugs the glyph, not the bar row.
    override func drawFocusRingMask() {
        NSBezierPath(
            roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5),
            xRadius: 4,
            yRadius: 4
        ).fill()
    }

    override var focusRingMaskBounds: NSRect {
        bounds
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            needsDisplay = true
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            needsDisplay = true
        }
        return resigned
    }
}
