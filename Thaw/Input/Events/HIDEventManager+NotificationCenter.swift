//
//  HIDEventManager+NotificationCenter.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import Combine
import Foundation
import MenuBarModel
import Observation

extension HIDEventManager {
    func enqueueNotificationCenterActivation(_ request: NotificationCenterActivation.Request) {
        notificationCenterActivation.enqueue(request)
    }

    func performNotificationCenterActivation(_ request: NotificationCenterActivation.Request) async {
        guard let appState else { return }
        let controller = appState.menuBarManager.sectionController
        let events = switch request {
        case let .clock(point): NotificationCenterEventReplay.clockClick(at: point)
        case let .shortcut(hotkey): NotificationCenterEventReplay.shortcut(hotkey)
        }
        guard !events.isEmpty else { return }
        guard let lease = notificationCenterLease() else { return }
        let isClock = if case .clock = request { true } else { false }
        await notificationCenterActivation.replay(
            begin: {
                guard controller.shouldBridgeClockActivation else { return .notRequired }
                let acquired = lease.begin()
                if acquired == .unavailable {
                    Self.diagLog.warning("Notification Center activation could not release concealment")
                }
                return acquired
            },
            restore: lease.restore,
            send: {
                for event in events {
                    event.post(tap: .cghidEventTap)
                }
                Self.diagLog.debug("Notification Center activation replayed without capture")
            },
            restoreOnceTaken: isClock
        )
    }

    /// A release that ran to its bound is logged as a warning.
    func makeNotificationCenterActivation() -> NotificationCenterActivation {
        NotificationCenterActivation(
            activate: { [weak self] request in
                await self?.performNotificationCenterActivation(request)
            },
            report: { outcome in
                switch outcome {
                case .panelOpened, .panelClosed:
                    Self.diagLog.debug("Notification Center release ended: \(String(describing: outcome))")
                case .panelNeverOpened, .panelDidNotClose:
                    Self.diagLog.warning("Notification Center release ran to its bound: \(String(describing: outcome))")
                }
            }
        )
    }

    /// The one way concealment is released for an activation and put back:
    /// lift the restriction and hold layout still meanwhile. No cover: the bar
    /// changes its own look as Notification Center opens, so a band painted
    /// from the bar as it was shows up as a discoloured strip.
    private func notificationCenterLease() -> (begin: () -> NotificationCenterActivation.Lease, restore: () -> Void)? {
        guard let appState else { return nil }
        let controller = appState.menuBarManager.sectionController
        return (
            begin: {
                guard controller.beginClockActivationBridge(scope: .global) else {
                    return .unavailable
                }
                appState.itemManager.beginNotificationCenterLayoutSuspension()
                return .acquired
            },
            restore: {
                controller.endClockActivationBridge()
                appState.itemManager.endNotificationCenterLayoutSuspension()
            }
        )
    }

    /// Active tap that replaces a Clock click while the kit's restriction
    /// is held. The native click cannot open Notification Center in that state,
    /// so the tap consumes the physical pair and replays the activation after
    /// the section controller has temporarily released only the assertion.
    var clockActivationTap: EventTap {
        if let openedClockActivationTap { return openedClockActivationTap }
        let tap = EventTap(
            label: "clockActivationTap",
            types: [.leftMouseDown, .leftMouseUp, .leftMouseDragged],
            location: .sessionEventTap,
            placement: .headInsertEventTap,
            option: .defaultTap
        ) { [weak self] _, event in
            guard let self else { return event }
            return handleClockActivation(event)
        }
        openedClockActivationTap = tap
        return tap
    }

    /// A completed press replays as a click; one dragged off the Clock gives back its release.
    private func finishClockPress(at location: CGPoint) {
        if let point = notificationCenterInput.endClockPress(at: location) {
            enqueueNotificationCenterActivation(.clock(point))
        } else {
            notificationCenterActivation.abandonPress()
        }
        // A held press kept the tap up; check it again now the release is in.
        Task { [weak self] in self?.synchronizeClockActivationTap() }
    }

    /// Claims a physical Clock click while the restriction is held: the pair is
    /// consumed here and the activation replayed once concealment is released.
    func handleClockActivation(_ event: CGEvent) -> CGEvent? {
        guard !NotificationCenterEventReplay.isReplay(event) else { return event }

        if event.type == .leftMouseDragged, notificationCenterInput.hasClockPress {
            notificationCenterInput.dragClockPress(to: event.location)
            return nil
        }
        if event.type == .leftMouseUp, notificationCenterInput.hasClockPress {
            finishClockPress(at: event.location)
            return nil
        }
        guard event.type == .leftMouseDown else { return event }
        notificationCenterInput.discardClockPress()
        guard isEnabled, let appState else { return event }
        let controller = appState.menuBarManager.sectionController
        guard controller.shouldBridgeClockActivation || notificationCenterActivation.isBusy else { return event }
        guard NotificationCenterActivation.isBridgeEnabled() || notificationCenterActivation.isBusy else { return event }
        // No AX walk, display query, or capture runs in this synchronous tap.
        guard let clock = SystemClockHitTest.systemClockItem(
            at: event.location,
            in: (onScreenItems?.items ?? []) + appState.itemManager.managedItems,
            menuBarBands: clockMenuBarBands
        ), controller.section(for: clock) == .visible, let lease = notificationCenterLease() else { return event }
        guard notificationCenterActivation.isBusy || !notificationCenterActivation.isPanelPresenting else { return event }
        // Release at mouse-down so the completed click replays with no added settle.
        // A press that can't be released passes through untouched.
        guard notificationCenterActivation.prepareLease(begin: lease.begin, restore: lease.restore) != .unavailable else {
            return event
        }
        notificationCenterInput.beginClockPress(at: event.location, bounds: clock.bounds)
        return nil
    }

    /// Bridges the Notification Center shortcut while the assertion is held; other input passes through.
    func handleNotificationCenterHotkey(_ event: CGEvent) -> CGEvent? {
        if NotificationCenterEventReplay.isReplay(event) {
            return event
        }

        let hotkey = notificationCenterHotkeys.first { $0.matches(event) }
        let needsBridge = notificationCenterActivation.isBusy
            || (appState?.menuBarManager.sectionController.shouldBridgeClockActivation == true
                && NotificationCenterActivation.isBridgeEnabled())
        let disposition = notificationCenterInput.key(
            type: event.type,
            code: CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode)),
            isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
            matches: hotkey != nil,
            shouldBridge: isEnabled && needsBridge
        )
        switch disposition {
        case .passThrough:
            return event
        case .consume:
            return nil
        case .activate:
            if let hotkey {
                enqueueNotificationCenterActivation(.shortcut(hotkey))
            }
            return nil
        }
    }
}

extension HIDEventManager {
    /// A subscription that brings the bridge taps up or down when Native hiding starts or stops.
    func nativeHidingFollower() -> Set<AnyCancellable> {
        guard let appState else { return [] }
        let experiment = appState.menuBarManager.nativeAppHidingExperiment
        let task = Task { @MainActor [weak self] in
            for await _ in Observations({ experiment.isActive }) {
                guard let self else { return }
                synchronizeClockActivationTap()
                synchronizeNotificationCenterHotkeyTap()
            }
        }
        return [AnyCancellable { task.cancel() }]
    }

    /// Keeps the shortcut last read, which includes the system's default Fn-N, and logs a change.
    func updateNotificationCenterHotkeys(_ hotkeys: [SystemNotificationCenterHotkey]) {
        if hotkeys != notificationCenterHotkeys {
            Self.diagLog.info("Notification Center shortcut bindings updated: \(hotkeys.count) enabled")
        }
        notificationCenterHotkeys = hotkeys
    }
}
