//
//  NativeOverflowInput.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import ThawAXCore
import ThawAXProvider

nonisolated struct NativeOverflowClick {
    let display: CGDirectDisplayID
    let frame: CGRect
    let agentPID: pid_t
    var dragged = false

    init?(
        display: CGDirectDisplayID,
        frame: CGRect,
        agentPID: pid_t,
        targetPID: pid_t,
        menuOwner: @autoclosure () -> pid_t?,
        flags: CGEventFlags
    ) {
        guard flags.isDisjoint(with: [.maskCommand, .maskControl, .maskAlternate, .maskShift]),
              targetPID == agentPID || targetPID == menuOwner()
        else { return nil }
        self.display = display
        self.frame = frame
        self.agentPID = agentPID
    }

    func shouldActivate(at point: CGPoint) -> Bool {
        !dragged && frame.contains(point)
    }
}

/// WindowServer can send the click to the active app, and delivering it to
/// MenuBarAgent does not guarantee a hit. Use the named control's own action.
@MainActor
final class NativeOverflowInput {
    private weak var manager: HIDEventManager?
    private var capturedClick: NativeOverflowClick?
    private var tap: EventTap?

    private func makeTap() -> EventTap {
        EventTap(
            label: "nativeOverflowClickTap",
            types: [.leftMouseDown, .leftMouseDragged, .leftMouseUp],
            location: .annotatedSessionEventTap,
            placement: .headInsertEventTap,
            option: .defaultTap
        ) { [weak self] _, event in
            guard let self else { return event }
            return handle(event)
        }
    }

    init(manager: HIDEventManager) {
        self.manager = manager
    }

    func refresh() {
        if capturedClick != nil || NSScreen.screens.contains(where: { $0.frameOfNotch != nil }) {
            let tap = tap ?? makeTap()
            self.tap = tap
            if tap.ensureValid(), !tap.isEnabled { tap.enable() }
        } else {
            tap?.invalidate()
            tap = nil
        }
    }

    private func handle(_ event: CGEvent) -> CGEvent? {
        if event.type == .leftMouseDragged, capturedClick != nil {
            capturedClick?.dragged = true
            return nil
        }
        if event.type == .leftMouseUp, let capturedClick {
            self.capturedClick = nil
            if capturedClick.shouldActivate(at: event.location), manager?.isEnabled == true {
                activate(capturedClick, at: event.unflippedLocation)
            }
            return nil
        }
        guard event.type == .leftMouseDown else { return event }
        capturedClick = nil
        guard manager?.isEnabled == true,
              let placed = MenuBarItemAXProvider.placedNativeOverflowControl(at: event.location),
              let agentPID = AXPrimitives.menuBarAgentPID()
        else { return event }

        capturedClick = NativeOverflowClick(
            display: placed.display,
            frame: placed.frame,
            agentPID: agentPID,
            targetPID: pid_t(event.getIntegerValueField(.eventTargetUnixProcessID)),
            menuOwner: NSWorkspace.shared.menuBarOwningApplication?.processIdentifier,
            flags: event.flags
        )
        return capturedClick == nil ? event : nil
    }

    private func activate(_ click: NativeOverflowClick, at point: CGPoint) {
        for panel in manager?.appState?.appearanceManager.overlayPanels ?? []
            where panel.owningScreen.displayID == click.display && panel.isOnActiveSpace
        {
            panel.followNativeOverflowClick(at: point)
        }
        Task {
            await AXPrimitives.pressMenuBarAgentOverflow(in: click.frame, on: click.display, agentPID: click.agentPID)
        }
    }
}
