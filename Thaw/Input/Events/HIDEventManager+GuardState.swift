//
//  HIDEventManager+GuardState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import ThawAXProvider

/// The button event number identifies both halves of a physical click.
struct BlankMenuBarPress {
    let number: Int64
    let screen: NSScreen
    let location: CGPoint
    let modifiers: NSEvent.ModifierFlags
    var dragged = false

    static nonisolated func completes(number: Int64, with event: CGEvent) -> Bool {
        event.type == .leftMouseUp
            && !MenuBarEventReplay.isReplay(event)
            && number == event.getIntegerValueField(.mouseEventNumber)
    }
}

/// Where a second press belongs to the double-click, in Core Graphics coordinates.
struct ShowOnClickGuardRegion {
    let frame: CGRect
    let displayID: CGDirectDisplayID
    /// The first click gave the app its menus back under the pointer, so a press on them counts too.
    let coversMenus: Bool
}

extension HIDEventManager {
    private func captureInlineBlankPress(_ event: CGEvent, appState: AppState) -> Bool {
        guard configuration.showOnClick,
              event.flags.isDisjoint(with: [.maskCommand, .maskShift, .maskControl, .maskAlternate]),
              let screen = NSScreen.screen(containingCGPoint: event.location),
              let notch = screen.frameOfNotch, event.location.x < notch.minX,
              let pointer = MouseHelpers.locationCoreGraphics,
              abs(pointer.x - event.location.x) <= 1, abs(pointer.y - event.location.y) <= 1,
              appState.menuBarManager.section(withName: .hidden)?.isEnabled == true,
              appState.menuBarManager.thawBarPanelIfCreated?.isVisible != true,
              shouldHandleBlankPress(at: event.location, appState: appState, screen: screen)
        else { return false }

        // The AppKit press ledger hasn't seen this event yet. Never use its
        // previous window to decide whether to intercept this click.
        let eventWindow = CGWindowID(exactly: event.getIntegerValueField(.mouseEventWindowUnderMousePointer))
        guard eventWindow.map({ $0 == 0 || !MenuBarAXQueries.isForeignWindow($0) }) != false,
              !isCursorOverForeignWidgetUIElement()
        else { return false }

        capturedBlankMenuBarPress = BlankMenuBarPress(
            number: event.getIntegerValueField(.mouseEventNumber),
            screen: screen,
            location: event.location,
            modifiers: []
        )
        return true
    }

    private func handleCapturedBlankPress(_ event: CGEvent) -> Bool {
        guard let press = capturedBlankMenuBarPress else { return false }
        if event.type == .leftMouseDragged {
            capturedBlankMenuBarPress?.dragged = true
            return true
        }
        if BlankMenuBarPress.completes(number: press.number, with: event) {
            capturedBlankMenuBarPress = nil
            if !press.dragged { completeShowOnClick(press, dismissedThawBar: false) }
            synchronizeShowOnClickTap()
            return true
        }
        if event.type == .leftMouseDown {
            capturedBlankMenuBarPress = nil
            synchronizeShowOnClickTap()
        }
        return false
    }

    func handleShowOnClickGuard(_ event: CGEvent) -> CGEvent? {
        guard !MenuBarEventReplay.isReplay(event) else { return event }
        defer { showOnClickGuardTap.holdsPress = holdsBackPress }
        expireShowOnClickGuardIfNeeded()

        if handleCapturedBlankPress(event) { return nil }
        if event.type == .leftMouseDragged, guardedMouseNumber != nil {
            return nil
        }
        if let guardedMouseNumber, BlankMenuBarPress.completes(number: guardedMouseNumber, with: event) {
            let priorState = guardMouseUpState
            self.guardedMouseNumber = nil
            guardMouseUpState = Self.nextGuardState(from: priorState, given: .mouseUp)
            if priorState == .swallowingThenDisarm {
                disarmShowOnClickGuard()
            }
            return nil
        }

        guard isEnabled, let appState, event.type == .leftMouseDown else { return event }
        let isDoubleClick = event.getIntegerValueField(.mouseEventClickState) == 2
        guard isDoubleClick || event.flags.contains(.maskAlternate), shouldSwallowGuardedPress(event) else {
            return captureInlineBlankPress(event, appState: appState) ? nil : event
        }

        guardedMouseNumber = event.getIntegerValueField(.mouseEventNumber)
        // Only click state 2 is the gesture; higher counts are not another double-click.
        if isDoubleClick,
           configuration.showOnClick,
           let alwaysHiddenSection = appState.menuBarManager.section(withName: .alwaysHidden),
           alwaysHiddenSection.isEnabled
        {
            cancelSmartRehide()
            alwaysHiddenSection.show()
            guardMouseUpState = Self.nextGuardState(from: guardMouseUpState, given: .swallowThenDisarm)
        } else if event.flags.contains(.maskAlternate),
                  let alwaysHiddenSection = appState.menuBarManager.section(withName: .alwaysHidden),
                  alwaysHiddenSection.isEnabled
        {
            cancelSmartRehide()
            alwaysHiddenSection.toggle()
            guardMouseUpState = Self.nextGuardState(from: guardMouseUpState, given: .swallowThenDisarm)
        } else {
            guardMouseUpState = Self.nextGuardState(from: guardMouseUpState, given: .swallow)
        }

        return nil
    }

    /// Tracks the state of the swallow/disarm lifecycle for the click guard tap.
    nonisolated enum GuardMouseUpState {
        /// No mouse-down has been swallowed; guard tap is idle between clicks.
        case idle
        /// A mouse-down was swallowed; swallow the matching mouse-up but keep
        /// the guard armed afterward (double-click window still open).
        case swallowing
        /// A mouse-down was swallowed and teardown is pending; swallow the
        /// matching mouse-up then fully disarm the guard.
        case swallowingThenDisarm
    }

    /// The input driving a GuardMouseUpState transition.
    nonisolated enum GuardMouseUpSignal {
        /// The mouse-up paired with the swallowed press arrived.
        case mouseUp
        /// A leftMouseDown landed in the guard region and should be
        /// swallowed while keeping the guard armed for the following
        /// mouse-up.
        case swallow
        /// A leftMouseDown landed in the guard region and completed an
        /// action (double-click reveal, option-click toggle) that also
        /// requires disarming the guard once the matching mouse-up is
        /// swallowed.
        case swallowThenDisarm
        /// The guard's deadline expired, or the guard is being torn down,
        /// while a mouse button may still be held; disarming must be
        /// deferred until the pending mouse-up is swallowed.
        case disarmRequested
    }

    /// Next GuardMouseUpState for the guard tap. Pure, so the swallow/disarm
    /// contract is testable without a live CGEventTap.
    static nonisolated func nextGuardState(
        from current: GuardMouseUpState,
        given signal: GuardMouseUpSignal
    ) -> GuardMouseUpState {
        switch signal {
        case .mouseUp:
            return .idle
        case .swallow:
            return .swallowing
        case .swallowThenDisarm:
            return .swallowingThenDisarm
        case .disarmRequested:
            return current == .idle ? .idle : .swallowingThenDisarm
        }
    }
}
