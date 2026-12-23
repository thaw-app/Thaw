//
//  HIDEventManager+ShowOnClick.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import Foundation
import MenuBarModel
import ThawAXProvider
import ThawCapture

extension HIDEventManager {
    // MARK: Handle Show On Click

    func beginShowOnClick(
        _ event: CGEvent?,
        appState: AppState,
        screen: NSScreen,
        modifierFlags: NSEvent.ModifierFlags
    ) {
        guard configuration.showOnClick, let event,
              shouldHandleBlankPress(at: event.location, appState: appState, screen: screen),
              !isPressOnForeignWidget()
        else { return }
        pendingBlankMenuBarPress = BlankMenuBarPress(
            number: event.getIntegerValueField(.mouseEventNumber),
            screen: screen,
            location: event.location,
            modifiers: modifierFlags
        )
    }

    func shouldHandleBlankPress(at clickLocation: CGPoint, appState: AppState, screen: NSScreen) -> Bool {
        // Don't claim the auto-hidden strip of another app's fullscreen space.
        isMouseInsideEmptyMenuBarSpace(appState: appState, screen: screen, clickLocation: clickLocation)
            && screen.isSystemMenuBarVisible()
    }

    func finishShowOnClick(with event: NSEvent) {
        guard let press = pendingBlankMenuBarPress, let cgEvent = event.cgEvent,
              BlankMenuBarPress.completes(number: press.number, with: cgEvent)
        else { return }
        pendingBlankMenuBarPress = nil
        completeShowOnClick(press, dismissedThawBar: MousePressLedger.shared.currentPressDismissedBar)
    }

    func completeShowOnClick(_ press: BlankMenuBarPress, dismissedThawBar: Bool) {
        // Leave the tap or AppKit monitor before changing MenuBarAgent's hit targets.
        Task { [weak self] in
            guard let self, isEnabled, configuration.showOnClick, let appState else { return }
            handleShowOnClick(in: press, appState: appState, dismissedThawBar: dismissedThawBar)
        }
    }

    /// The gesture is timed from pendingMenuBarClick rather than the event's
    /// clickCount, which cannot see a first click that revealed nothing.
    private func handleShowOnClick(in press: BlankMenuBarPress, appState: AppState, dismissedThawBar: Bool) {
        let screen = press.screen
        let modifierFlags = press.modifiers
        let hiddenIsOut = appState.menuBarManager.section(withName: .hidden)?.isHidden == false
        Self.diagLog.debug(
            "click: empty menu bar space, hidden section \(hiddenIsOut ? "shown" : "hidden"), hover pending \(String(describing: pendingHoverAction))"
        )

        // A second click inside the double-click window is the always-hidden
        // gesture, timed here because clickCount cannot see a quiet first click.
        if let pending = pendingMenuBarClick,
           pending.displayID == screen.displayID,
           ContinuousClock.now - pending.timestamp < Self.menuBarClickPairingWindow()
        {
            cancelPendingMenuBarClick()
            // Not re-armed: the first click's guard is still inside its window,
            // and re-arming resets guardMouseUpState, stranding the mouse-up.
            Self.diagLog.debug("click: second click, toggling always-hidden")
            revealSection(.alwaysHidden)
            return
        }

        if modifierFlags.contains(.control) {
            cancelPendingMenuBarClick()
            disarmShowOnClickGuard()
            handleSecondaryContextMenu(appState: appState, screen: screen, modifierFlags: modifierFlags)
            return
        }

        if modifierFlags.contains(.option) {
            cancelPendingMenuBarClick()
            disarmShowOnClickGuard()
            if let alwaysHiddenSection = appState.menuBarManager.section(withName: .alwaysHidden),
               alwaysHiddenSection.isEnabled
            {
                revealSection(.alwaysHidden)
            }
            return
        }

        handlePlainShowOnClick(appState: appState, screen: screen, clickLocation: press.location, dismissedThawBar: dismissedThawBar)
    }

    private func handlePlainShowOnClick(appState: AppState, screen: NSScreen, clickLocation: CGPoint, dismissedThawBar: Bool) {
        guard
            let hiddenSection = appState.menuBarManager.section(withName: .hidden),
            hiddenSection.isEnabled
        else {
            return
        }

        // With always-hidden showing in the Thaw Bar, a plain click closes it
        // rather than switching the bar to the hidden section.
        if appState.menuBarManager.thawBarPanelIfCreated?.currentSection == .alwaysHidden,
           let alwaysHiddenSection = appState.menuBarManager.section(withName: .alwaysHidden)
        {
            cancelPendingMenuBarClick()
            disarmShowOnClickGuard()
            Self.diagLog.debug("click: closing always-hidden in the Thaw Bar")
            alwaysHiddenSection.hide()
            return
        }

        // Already out, or the Thaw Bar's outside-click monitor closed it on this
        // press: put it away and don't reveal it again.
        if !hiddenSection.isHidden || dismissedThawBar {
            let alwaysHiddenSection = appState.menuBarManager.section(withName: .alwaysHidden)
            if Self.closingClickPairs(
                dismissedThawBar: dismissedThawBar,
                isAlwaysHiddenEnabled: alwaysHiddenSection?.isEnabled == true,
                isAlwaysHiddenShown: alwaysHiddenSection?.isHidden == false
            ) {
                let coversMenus = appState.menuBarManager.applicationMenuHider.isHidingApplicationMenus
                beginMenuBarClickPairing(on: screen.displayID) {
                    armShowOnClickGuard(screen: screen, at: clickLocation, coversMenus: coversMenus)
                }
            } else {
                cancelPendingMenuBarClick()
                disarmShowOnClickGuard()
            }
            Self.diagLog.debug("click: hiding the hidden section")
            hiddenSection.hide()
            return
        }
        Self.diagLog.debug("click: revealing the hidden section")

        // Reveal at once instead of waiting out the double-click interval; a
        // second click still reveals always-hidden on top.
        guard appState.menuBarManager.section(withName: .alwaysHidden)?.isEnabled == true else {
            cancelPendingMenuBarClick()
            disarmShowOnClickGuard()
            revealSection(.hidden)
            return
        }

        beginMenuBarClickPairing(on: screen.displayID) {
            armShowOnClickGuard(screen: screen, at: clickLocation)
        }
        revealSection(.hidden)
    }

    /// Whether a click that closes the hidden section can be the first of a double-click that shows Always Hidden.
    static nonisolated func closingClickPairs(
        dismissedThawBar: Bool,
        isAlwaysHiddenEnabled: Bool,
        isAlwaysHiddenShown: Bool
    ) -> Bool {
        !dismissedThawBar && isAlwaysHiddenEnabled && !isAlwaysHiddenShown
    }

    /// Only pair clicks when the tap can protect newly revealed items from the second press.
    func beginMenuBarClickPairing(on display: CGDirectDisplayID, armGuard: () -> Bool) {
        cancelPendingMenuBarClick()
        guard armGuard() else { return }
        let timestamp = ContinuousClock.now
        pendingMenuBarClick = (timestamp, display)
        pendingMenuBarClickTask = Task { [weak self] in
            do {
                try await Task.sleep(for: Self.menuBarClickPairingWindow())
            } catch {
                return
            }
            guard let self, self.pendingMenuBarClick?.timestamp == timestamp else { return }
            self.pendingMenuBarClick = nil
            self.pendingMenuBarClickTask = nil
        }
    }

    /// Forgets the first click, so a superseding gesture is not read as its
    /// second.
    func cancelPendingMenuBarClick() {
        pendingMenuBarClickTask?.cancel()
        pendingMenuBarClickTask = nil
        pendingMenuBarClick = nil
    }

    /// Drops a pending smart rehide, so a section the user has just revealed
    /// is not put away by the click that preceded the reveal.
    func cancelSmartRehide() {
        rehideController?.note(.inputReveal)
    }

    /// Reveals section at once, the way a scroll does, or puts it away if
    /// it is already out.
    ///
    /// Not under the reveal mask: the mask waits for a fresh capture, so a
    /// click would pay a cold stream start that a scroll does not.
    private func revealSection(_ name: MenuBarSection.Name) {
        guard let appState, let section = appState.menuBarManager.section(withName: name) else { return }
        cancelSmartRehide()
        // A click takes the section over from hover, with the full rehide delay.
        isHoverReveal = false
        if section.isHidden {
            section.show()
        } else {
            section.hide()
        }
    }

    private func armShowOnClickGuard(screen: NSScreen, at clickLocation: CGPoint, coversMenus: Bool = false) -> Bool {
        guard let menuBarHeight = screen.getMenuBarHeight() else {
            disarmShowOnClickGuard()
            return false
        }

        let protectionWidth = max(44, menuBarHeight * 2)
        let displayBounds = CGDisplayBounds(screen.displayID)
        showOnClickGuardRegion = ShowOnClickGuardRegion(
            frame: CGRect(
                x: clickLocation.x - protectionWidth / 2,
                y: displayBounds.minY,
                width: protectionWidth,
                height: menuBarHeight + 3
            ).intersection(displayBounds),
            displayID: screen.displayID,
            coversMenus: coversMenus
        )
        let deadline = ContinuousClock.now + Self.menuBarClickPairingWindow()
        showOnClickGuardDeadline = deadline
        guardMouseUpState = .idle
        guardedMouseNumber = nil

        guard showOnClickGuardTap.ensureRunning() else {
            disarmShowOnClickGuard()
            return false
        }

        let display = screen.displayID
        let probesNativeOverflow = screen.frameOfNotch != nil
        clickGuardSlot.replace { [weak self] ticket in
            if probesNativeOverflow {
                // The system can place the chevrons between the first and second press.
                while !Task.isCancelled, ContinuousClock.now < deadline {
                    await MenuBarItemAXProvider.refreshPlacedNativeOverflow(on: display)
                    let next = min(deadline, .now + .milliseconds(32))
                    guard (try? await Task.sleep(until: next)) != nil else { return }
                }
            } else {
                guard (try? await Task.sleep(until: deadline)) != nil else { return }
            }
            guard let self, clickGuardSlot.isCurrent(ticket) else { return }
            expireShowOnClickGuard()
        }
        return true
    }

    private func expireShowOnClickGuard() {
        let deferredState = Self.nextGuardState(from: guardMouseUpState, given: .disarmRequested)
        if deferredState != .idle {
            // Mouse button is still held; defer full teardown until the
            // swallowed mouse-up arrives so the tap stays active.
            guardMouseUpState = deferredState
            showOnClickGuardDeadline = nil
            showOnClickGuardRegion = nil
            clickGuardSlot.cancel()
            scheduleDeferredShowOnClickGuardDisarm()
            return
        }

        disarmShowOnClickGuard()
    }

    func disarmShowOnClickGuard() {
        // Defer disarming until the swallowed mouse-up arrives, so a stray
        // mouse-up never reaches the system.
        let deferredState = Self.nextGuardState(from: guardMouseUpState, given: .disarmRequested)
        if deferredState != .idle {
            guardMouseUpState = deferredState
            scheduleDeferredShowOnClickGuardDisarm()
            return
        }

        clickGuardSlot.cancel()
        deferredDisarmSlot.cancel()
        showOnClickGuardDeadline = nil
        showOnClickGuardRegion = nil
        guardMouseUpState = .idle
        guardedMouseNumber = nil
        stopShowOnClickTapIfIdle()
    }

    func stopShowOnClickTapIfIdle() {
        if !isEnabled, capturedBlankMenuBarPress == nil, guardedMouseNumber == nil {
            showOnClickGuardTap.stop()
        }
    }

    private func scheduleDeferredShowOnClickGuardDisarm() {
        deferredDisarmSlot.replace { [weak self] ticket in
            guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
            guard let self, deferredDisarmSlot.isCurrent(ticket), guardMouseUpState == .swallowingThenDisarm else { return }
            guardMouseUpState = .idle
            disarmShowOnClickGuard()
        }
    }

    /// Tears down the guard if its deadline has passed. Call this before
    /// reading the guard from the event tap.
    func expireShowOnClickGuardIfNeeded() {
        guard let deadline = showOnClickGuardDeadline, deadline <= .now else {
            return
        }
        expireShowOnClickGuard()
    }

    /// The arrows and the items they reveal still take clicks during Thaw's double-click window.
    static nonisolated func shouldSwallowClick(
        clickLocation: CGPoint,
        guardRegion: CGRect,
        withinDoubleClickWindow: Bool,
        nativeOverflowBounds: [CGRect]
    ) -> Bool {
        withinDoubleClickWindow && guardRegion.contains(clickLocation)
            && !nativeOverflowBounds.contains { $0.contains(clickLocation) }
    }

    func shouldSwallowGuardedPress(_ event: CGEvent) -> Bool {
        guard let region = showOnClickGuardRegion,
              let deadline = showOnClickGuardDeadline
        else {
            return false
        }

        let nativeOverflowBounds = MenuBarItemAXProvider.nativeOverflowHitBounds(on: region.displayID)
        guard Self.shouldSwallowClick(
            clickLocation: event.location,
            guardRegion: region.frame,
            withinDoubleClickWindow: deadline > .now,
            nativeOverflowBounds: nativeOverflowBounds
        ) else { return false }
        guard !region.coversMenus,
              let screen = NSScreen.screen(containingCGPoint: event.location)
        else { return true }
        return !isMouseInsideApplicationMenuClickRegion(screen: screen, at: event.location)
    }

    // MARK: Handle Smart Rehide

    /// The rehide controller checks these click-time conditions only under smart rehide.
    func handleSmartRehide(
        with event: NSEvent,
        appState: AppState,
        screen: NSScreen
    ) {
        rehideController?.note(.outsideClick { [self] in
            // Clicking the visible control item or the Thaw Bar drives the sections, so it never rehides them.
            if
                let controlItem = appState.menuBarManager.controlItem(withName: .visible),
                Self.isClick(in: event.window, onControlItemWindow: controlItem.window)
            {
                return false
            }
            if let thawBarPanel = appState.menuBarManager.thawBarPanelIfCreated,
               event.window === thawBarPanel || thawBarPanel.openFolderBar.map({ event.window === $0 }) == true
            {
                return false
            }

            // Clicks on the menu bar itself belong to the show-on-click path.
            return appState.menuBarManager.hasVisibleSection
                && !isMouseInsideMenuBar(screen: screen)
        })
    }
}
