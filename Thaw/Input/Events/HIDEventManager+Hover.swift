//
//  HIDEventManager+Hover.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import Foundation
import MenuBarModel

extension HIDEventManager {
    enum HoverAction {
        case show
        case hide
    }

    /// Short hide delay after leaving the menu bar and Thaw Bar; an open menu still retains the reveal.
    /// Using the longer rehide interval lets repeated pointer brushes keep hover reveals open.
    static let hoverRevealHideDelay: TimeInterval = 1

    /// The latch blocks reveals after explicit clicks or hotkeys, but not conceal-on-leave.
    /// Concealing resets the latch for the next hover cycle.
    static nonisolated func shouldProcessHover(
        showOnHover: Bool,
        showOnHoverAllowed: Bool,
        sectionIsHidden: Bool
    ) -> Bool {
        showOnHover && (!sectionIsHidden || showOnHoverAllowed)
    }

    /// Whether hover reveals and hides wait while ⌘ is down or an item is being ⌘-dragged.
    /// Showing or hiding a section reflows the bar, which shouldn't happen under a
    /// drag MenuBarAgent is handling.
    static nonisolated func holdsHoverChanges(
        modifierFlags: NSEvent.ModifierFlags,
        isDraggingMenuBarItem: Bool
    ) -> Bool {
        isDraggingMenuBarItem || modifierFlags.contains(.command)
    }

    private var hoverChangesAreHeld: Bool {
        Self.holdsHoverChanges(modifierFlags: NSEvent.modifierFlags, isDraggingMenuBarItem: isDraggingMenuBarItem)
    }

    func scheduleHoverRearmChecks(appState: AppState) {
        hoverRearmSlot.replace { [weak self, weak appState] ticket in
            guard let self, let appState else {
                return
            }

            for attempt in 0 ..< 12 {
                do {
                    try await Task.sleep(for: attempt == 0 ? .milliseconds(50) : .milliseconds(200))
                } catch {
                    return
                }

                guard
                    hoverRearmSlot.isCurrent(ticket),
                    isEnabled,
                    configuration.showOnHover,
                    appState.menuBarManager.showOnHoverAllowed
                else {
                    return
                }

                if needsMouseMovedTap(appState: appState) {
                    _ = mouseMovedTap.ensureValid()
                    mouseMovedTap.start()
                }

                guard let screen = NSScreen.screenWithMouse ?? NSScreen.activeMenuBarScreenOrMain else {
                    continue
                }

                guard isMouseInsideMenuBar(screen: screen, padding: 80) else {
                    return
                }

                handleShowOnHover(appState: appState, screen: screen)

                if pendingHoverAction == .show ||
                    !(appState.menuBarManager.section(withName: .hidden)?.isHidden ?? true)
                {
                    return
                }
            }
        }
    }

    // MARK: Follow The Pointer

    /// Acts on where the pointer is now.
    func followPointer() {
        guard let appState, let screen = NSScreen.screenWithMouseOrMain else {
            return
        }
        let screenID = screen.displayID

        if screenID != lastMouseScreenID {
            lastMouseScreenID = screenID
            appState.menuBarManager.updateControlItemStates(for: screen)
        }

        activeDisplayWatcher?.check(throttled: true)

        if isMouseInsideMenuBar(screen: screen),
           let mouseLocation = MouseHelpers.locationCoreGraphics
        {
            pointerAXCache.refreshForeignWidget(at: mouseLocation)
            pointerAXCache.refreshDrawnBarIfStale()
        }
        handleShowOnHover(appState: appState, screen: screen)
        handleMenuBarTooltip(appState: appState, screen: screen)
    }

    /// Follows the pointer a moment later if the throttle skipped its last move, so one that stops on
    /// the menu bar isn't missed.
    func followPointerAfterSkippedMove() {
        guard !skippedMoveSlot.isRunning else {
            return
        }
        skippedMoveSlot.replace { [weak self] _ in
            guard
                (try? await Task.sleep(for: .seconds(MouseMoveThrottle.gap))) != nil,
                let self,
                isEnabled,
                mouseMoveThrottle.takeSkipped()
            else {
                return
            }
            followPointer()
        }
    }

    // MARK: Handle Show On Hover

    /// Cancel only the specified action when the pointer leaves its arming region, preventing late changes.
    private func cancelPendingHover(_ action: HoverAction) {
        guard pendingHoverAction == action else {
            return
        }
        hoverSlot.cancel()
        pendingHoverAction = nil
    }

    /// The ticket prevents superseded tasks from clearing their replacement's state.
    private func scheduleHover(
        _ action: HoverAction,
        after delay: TimeInterval,
        then body: @escaping @MainActor () async -> Void
    ) {
        pendingHoverAction = action
        hoverSlot.replace { [self] ticket in
            defer {
                if hoverSlot.isCurrent(ticket), pendingHoverAction == action {
                    pendingHoverAction = nil
                }
            }
            guard (try? await Task.sleep(for: .seconds(delay))) != nil else { return }
            await body()
        }
    }

    /// Reveal and hide share one pending task so pointer sweeps cannot queue contradictory changes.
    func handleShowOnHover(appState: AppState, screen: NSScreen) {
        // Do not assume the hidden section exists.
        guard
            let hiddenSection = appState.menuBarManager.section(
                withName: .hidden
            )
        else {
            return
        }
        releaseHoverPauseIfPointerLeft(appState: appState, screen: screen)
        releaseThawIconHoverLatchIfPointerLeft(appState: appState)

        guard Self.shouldProcessHover(
            showOnHover: configuration.showOnHover,
            showOnHoverAllowed: appState.menuBarManager.showOnHoverAllowed,
            sectionIsHidden: hiddenSection.isHidden
        ) else {
            return
        }

        guard !hoverChangesAreHeld else {
            if let pending = pendingHoverAction {
                Self.diagLog.debug("hover: held while ⌘ is down or an item is dragged")
                cancelPendingHover(pending)
            }
            return
        }

        guard hiddenSection.isHidden else {
            armHoverHide(hiddenSection, appState: appState, screen: screen)
            return
        }
        // Whatever revealed the section last, it is closed now.
        isHoverReveal = false
        armHoverShow(hiddenSection, appState: appState, screen: screen)
    }

    /// Arms a reveal while the pointer rests on empty menu bar space or Thaw's
    /// icon, and no foreign widget has claimed the spot; cancels one otherwise.
    private func armHoverShow(
        _ hiddenSection: MenuBarSection,
        appState: AppState,
        screen: NSScreen
    ) {
        // Pending reveals use geometry to avoid AX walks and foreign-widget hit-tests on every move.
        // The task rechecks items, app menus, and widgets before revealing.
        guard pendingHoverAction != .show else {
            if
                !isMouseInsideMenuBar(screen: screen)
                || isMouseInsideNotch(screen: screen)
            {
                Self.diagLog.debug("hover show: cancelled, the pointer left the menu bar")
                cancelPendingHover(.show)
            }
            return
        }
        guard
            isMouseOnHoverRevealSpot(appState: appState, screen: screen),
            !isCursorOverForeignWidgetUIElement()
        else {
            return
        }
        Self.diagLog.debug("hover show: armed for \(configuration.showOnHoverDelay) s")
        scheduleHover(.show, after: configuration.showOnHoverDelay) {
            guard !self.hoverChangesAreHeld else {
                Self.diagLog.debug("hover show: skipped, ⌘ is down or an item is dragged")
                return
            }
            // Recheck the spot and enabled state, skipped while the reveal was pending.
            guard
                self.isEnabled,
                self.isMouseOnHoverRevealSpot(appState: appState, screen: screen)
            else {
                Self.diagLog.debug("hover show: skipped, the pointer is no longer over empty menu bar space or the Thaw icon")
                return
            }
            // A fresh read after the cached arm keeps hung-widget delays off the event taps.
            // A press on the Thaw icon during the read latches it; revealing then would race the click.
            guard await !(self.isCursorOverForeignWidgetUIElementFresh()),
                  !Task.isCancelled,
                  self.isEnabled,
                  self.isMouseOnHoverRevealSpot(appState: appState, screen: screen)
            else {
                Self.diagLog.debug("hover show: skipped, the pointer is over another app's widget or moved")
                return
            }
            self.cancelSmartRehide()
            Self.diagLog.debug("hover show: revealing")
            hiddenSection.show(on: screen)
            self.isHoverReveal = true
            Self.thawIconHoverGate.noteHoverReveal(at: .now)
        }
    }

    /// Arms a hide once the pointer has left both the retention band under the
    /// menu bar and the Thaw Bar, and cancels one otherwise.
    private func armHoverHide(
        _ hiddenSection: MenuBarSection,
        appState: AppState,
        screen: NSScreen
    ) {
        guard
            !isMouseInsideMenuBarHoverBand(screen: screen),
            !isMouseInsideThawBar(appState: appState)
        else {
            if pendingHoverAction == .hide {
                Self.diagLog.debug("hover hide: cancelled, the pointer is back on the menu bar or the Thaw Bar")
            }
            cancelPendingHover(.hide)
            return
        }
        // With auto-rehide off, leave the section open until an explicit close action.
        guard configuration.autoRehide else {
            if pendingHoverAction == .hide {
                Self.diagLog.debug("hover hide: not armed, Hide automatically is off")
            }
            cancelPendingHover(.hide)
            return
        }
        guard pendingHoverAction != .hide else {
            return
        }
        // Hover reveals close quickly after leaving both bars; clicks and hotkeys use the user's rehide interval.
        let delay = isHoverReveal ? Self.hoverRevealHideDelay : configuration.rehideInterval
        Self.diagLog.debug("hover hide: armed for \(delay) s (\(isHoverReveal ? "hover reveal" : "rehide interval"))")
        scheduleHover(.hide, after: delay) {
            // Recheck settings and the retention band; cursor tremor at the bar edge must not trigger a reveal-hide loop.
            guard
                self.isEnabled,
                self.configuration.autoRehide,
                !self.isMouseInsideMenuBarHoverBand(screen: screen),
                !self.isMouseInsideThawBar(appState: appState)
            else {
                Self.diagLog.debug("hover hide: skipped, the pointer came back or the setting changed")
                return
            }
            // Don't hide while the user is interacting with an open menu.
            if await self.menuOpenMonitor?.isAnyMenuOpen() == true {
                Self.diagLog.debug("hover hide: skipped, a menu is open")
                return
            }
            // The await can allow newer pointer events to rearm or cancel this hide; recheck before hiding.
            guard
                !Task.isCancelled,
                !self.hoverChangesAreHeld,
                self.isEnabled,
                self.configuration.autoRehide,
                !self.isMouseInsideMenuBarHoverBand(screen: screen),
                !self.isMouseInsideThawBar(appState: appState)
            else {
                return
            }
            Self.diagLog.debug("hover hide: hiding")
            self.isHoverReveal = false
            hiddenSection.hide()
        }
    }

    /// Whether the mouse-moved event tap should be active based on current settings.
    func needsMouseMovedTap(appState: AppState) -> Bool {
        configuration.showOnHover ||
            configuration.showMenuBarTooltips ||
            appState.settings.displaySettings.isAlwaysShowEnabledOnAnyDisplay
    }

    // MARK: Handle Show On Scroll

    /// A scroll that started on the Sound item is only ever the volume's.
    func receiveScroll(_ event: NSEvent) {
        guard isEnabled, let appState, !handleSoundItemScroll(with: event, appState: appState) else { return }
        if configuration.showOnScroll, let screen = NSScreen.activeMenuBarScreenOrMain {
            handleShowOnScroll(with: event, appState: appState, screen: screen)
        }
    }

    /// Reveals or puts away the hidden section when the user scrolls over
    /// empty menu bar space or Thaw's icon, following the direction of the gesture.
    /// The icon counts because revealed items can fill the bar, leaving no empty space to scroll back on (#1160).
    func handleShowOnScroll(
        with event: NSEvent,
        appState: AppState,
        screen: NSScreen
    ) {
        guard
            configuration.showOnScroll,
            isMouseInsideEmptyMenuBarSpace(appState: appState, screen: screen) || isMouseOnShownThawIcon(appState: appState),
            !isCursorOverForeignWidgetUIElement(),
            let hiddenSection = appState.menuBarManager.section(
                withName: .hidden
            )
        else {
            return
        }

        // Average axes to handle trackpads and wheels consistently; ignore small, unintentional flicks.
        let threshold: CGFloat = 5
        let delta = (event.scrollingDeltaX + event.scrollingDeltaY) / 2
        if delta > threshold {
            cancelSmartRehide()
            hiddenSection.show(on: screen)
        } else if delta < -threshold {
            hiddenSection.hide()
        }
    }
}
