//
//  NativeOverflowInput.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import Combine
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
    private var notchedDisplays: [CGDirectDisplayID] = []
    private var targetPoll: AnyCancellable?
    private var isSampling = false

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
        notchedDisplays = NSScreen.screens.compactMap { $0.frameOfNotch == nil ? nil : $0.displayID }
        if capturedClick != nil || !notchedDisplays.isEmpty {
            let tap = tap ?? makeTap()
            self.tap = tap
            if tap.ensureValid(), !tap.isEnabled { tap.enable() }
        } else {
            tap?.invalidate()
            tap = nil
        }

        guard !notchedDisplays.isEmpty, tap?.isEnabled == true else {
            targetPoll = nil
            return
        }
        if targetPoll == nil {
            // Click routing needs its own fresh seats even when tint and shape are off.
            let sample: @MainActor () async -> Void = { [weak self] in await self?.sampleTargets() }
            targetPoll = IdleGate.shared.repeating(every: 0.25, tolerance: 0.025, mode: .common, onResume: sample, tick: sample)
        }
    }

    private func sampleTargets() async {
        guard !isSampling, manager?.isEnabled == true else { return }
        isSampling = true
        defer { isSampling = false }
        for display in notchedDisplays {
            guard !Task.isCancelled, manager?.isEnabled == true else { return }
            await MenuBarItemAXProvider.refreshPlacedNativeOverflow(on: display)
        }
    }

    private func handle(_ event: CGEvent) -> CGEvent? {
        guard !NotificationCenterEventReplay.isReplay(event) else { return event }
        if event.type == .leftMouseDragged, capturedClick != nil {
            capturedClick?.dragged = true
            return nil
        }
        if event.type == .leftMouseUp, let capturedClick {
            self.capturedClick = nil
            if capturedClick.shouldActivate(at: event.location), manager?.isEnabled == true {
                activate(capturedClick, releaseAt: event.location, appKitPoint: event.unflippedLocation)
            }
            return nil
        }
        guard event.type == .leftMouseDown else { return event }
        capturedClick = nil
        guard manager?.isEnabled == true,
              let placed = MenuBarItemAXProvider.placedNativeOverflowControl(at: event.location),
              notchedDisplays.contains(placed.display),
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

    private func activate(_ click: NativeOverflowClick, releaseAt point: CGPoint, appKitPoint: CGPoint) {
        for panel in manager?.appState?.appearanceManager.overlayPanels ?? []
            where panel.owningScreen.displayID == click.display && panel.isOnActiveSpace
        {
            panel.followNativeOverflowClick(at: appKitPoint)
        }
        Task { [weak self] in
            switch await AXPrimitives.pressMenuBarAgentOverflow(at: point, on: click.display, agentPID: click.agentPID) {
            case .pressed:
                return
            case .notAtPoint:
                // The old hit region no longer belongs to the chevron.
                break
            case .lookupUnavailable:
                HIDEventManager.diagLog.debug("Native overflow click: the control could not be read")
            case let .actionFailed(error):
                // AX can report a timeout after an action ran. Never replay or double-press.
                HIDEventManager.diagLog.debug("Native overflow click: AXPress returned \(error.rawValue)")
            }
            await self?.sampleTargets()
        }
    }
}
