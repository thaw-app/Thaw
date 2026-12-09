//
//  NativeMenuBarInput.swift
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
    private let press: CGEvent
    var dragged = false

    init?(
        display: CGDirectDisplayID,
        frame: CGRect,
        agentPID: pid_t,
        press: CGEvent,
        menuOwner: @autoclosure () -> pid_t?
    ) {
        let targetPID = pid_t(press.getIntegerValueField(.eventTargetUnixProcessID))
        guard press.flags.isDisjoint(with: [.maskCommand, .maskControl, .maskAlternate, .maskShift]),
              targetPID == agentPID || targetPID == menuOwner()
        else { return nil }
        self.display = display
        self.frame = frame
        self.agentPID = agentPID
        self.press = press
    }

    func shouldActivate(at point: CGPoint) -> Bool {
        !dragged && frame.contains(point)
    }

    /// Give MenuBarAgent the original pair only when no AX action was attempted
    /// and recent placement still puts the chevron under both halves of the click.
    func replayIfNeeded(
        after result: MenuBarAgentWindow.OverflowPressResult,
        release: CGEvent,
        currentAgentPID: @autoclosure () -> pid_t?,
        placement: @autoclosure () -> (display: CGDirectDisplayID, frame: CGRect)?,
        post: (CGEvent, pid_t) -> Void
    ) {
        guard result == .lookupUnavailable,
              let placement = placement(), placement.display == display,
              placement.frame.contains(press.location), placement.frame.contains(release.location),
              currentAgentPID() == agentPID,
              let down = press.copy(), let up = release.copy()
        else { return }
        MenuBarEventReplay.mark(down)
        MenuBarEventReplay.mark(up)
        post(down, agentPID)
        post(up, agentPID)
    }
}

/// Keep the pair together so only a complete click can recover a title.
nonisolated struct NativeApplicationMenuClick {
    let owner: pid_t
    let titleFrame: CGRect
    let needsRedirection: Bool
    private let number: Int64
    var dragged = false

    init?(
        press: CGEvent,
        owner: pid_t,
        agentPID: @autoclosure () -> pid_t?,
        titleFrame: @autoclosure () -> CGRect?,
        isTrackingMenu: @autoclosure () -> Bool
    ) {
        let target = press.getIntegerValueField(.eventTargetUnixProcessID)
        let needsRedirection = target == Int64(owner)
        guard press.flags.isDisjoint(with: [.maskCommand, .maskControl, .maskAlternate, .maskShift]),
              needsRedirection || agentPID().map(Int64.init) == target,
              let frame = titleFrame(), frame.contains(press.location),
              !isTrackingMenu()
        else { return nil }
        self.owner = owner
        self.titleFrame = frame
        self.needsRedirection = needsRedirection
        number = press.getIntegerValueField(.mouseEventNumber)
    }

    func matches(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.mouseEventNumber) == number
    }

    func shouldOpen(at point: CGPoint, currentOwner: pid_t?) -> Bool {
        !dragged && currentOwner == owner && titleFrame.contains(point)
    }
}

/// Recover clicks on notched displays using the native action of the control
/// under the pointer. Posting directly to MenuBarAgent can miss the same hit.
@MainActor
final class NativeMenuBarInput {
    private enum Click {
        case overflow(NativeOverflowClick)
        case application(NativeApplicationMenuClick)
    }

    private weak var manager: HIDEventManager?
    private var capturedClick: Click?
    private var applicationRecovery: Task<Void, Never>?
    private var tap: EventTap?
    private var notchedDisplays: [CGDirectDisplayID] = []
    private var targetPoll: AnyCancellable?
    private var isSampling = false

    private func makeTap() -> EventTap {
        EventTap(
            label: "nativeMenuBarClickTap",
            types: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown, .otherMouseDown, .keyDown],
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
        guard !MenuBarEventReplay.isReplay(event) else { return event }
        switch event.type {
        case .leftMouseDown:
            cancelApplicationRecovery()
            return beginClick(event)
        case .rightMouseDown, .otherMouseDown, .keyDown:
            cancelApplicationRecovery()
        case .leftMouseDragged:
            return drag(event)
        case .leftMouseUp:
            if let capturedClick, finish(capturedClick, with: event) { return nil }
        default:
            break
        }
        return event
    }

    private func cancelApplicationRecovery() {
        applicationRecovery?.cancel()
        applicationRecovery = nil
    }

    private func drag(_ event: CGEvent) -> CGEvent? {
        switch capturedClick {
        case var .overflow(click):
            click.dragged = true
            capturedClick = .overflow(click)
            return nil
        case var .application(click):
            guard click.matches(event) else { return event }
            click.dragged = true
            capturedClick = .application(click)
            return click.needsRedirection ? nil : event
        case nil:
            return event
        }
    }

    private func beginClick(_ event: CGEvent) -> CGEvent? {
        guard let manager, manager.isEnabled else {
            capturedClick = nil
            return event
        }
        capturedClick = capture(event, manager: manager)
        switch capturedClick {
        case .overflow: return nil
        case let .application(click): return click.needsRedirection ? nil : event
        case nil: return event
        }
    }

    private func finish(_ click: Click, with release: CGEvent) -> Bool {
        switch click {
        case let .overflow(click):
            capturedClick = nil
            if click.shouldActivate(at: release.location), manager?.isEnabled == true {
                activate(click, release: release)
            }
        case let .application(click):
            guard click.matches(release) else { return false }
            capturedClick = nil
            if manager?.isEnabled == true, click.shouldOpen(at: release.location, currentOwner: Self.menuOwner) {
                applicationRecovery = Task { [weak self] in
                    if !click.needsRedirection {
                        // Let the mouse event reach MenuBarAgent before checking for its popup.
                        try? await Task.sleep(for: .milliseconds(90))
                    }
                    guard self?.manager?.isEnabled == true else { return }
                    await Self.openApplicationMenu(click)
                }
            }
            return click.needsRedirection
        }
        return true
    }

    private func capture(_ press: CGEvent, manager: HIDEventManager) -> Click? {
        let point = press.location
        if let placed = MenuBarItemAXProvider.placedNativeOverflowControl(at: point),
           notchedDisplays.contains(placed.display),
           let agentPID = AXPrimitives.menuBarAgentPID(),
           let click = NativeOverflowClick(
               display: placed.display, frame: placed.frame, agentPID: agentPID, press: press, menuOwner: Self.menuOwner
           )
        {
            return .overflow(click)
        }

        guard let screen = NSScreen.screen(containingCGPoint: point),
              let notch = screen.frameOfNotch, point.x < notch.minX,
              let owner = Self.menuOwner, !AXPrimitives.isOwnProcess(owner),
              let click = NativeApplicationMenuClick(
                  press: press,
                  owner: owner,
                  agentPID: AXPrimitives.menuBarAgentPID(),
                  titleFrame: manager.pointerAXCache.applicationMenuFrames(for: owner)?.first { $0.contains(point) },
                  isTrackingMenu: AXPrimitives.isTrackingOpenMenu(pid: owner)
              ),
              screen.isSystemMenuBarVisible()
        else { return nil }
        return .application(click)
    }

    private static var menuOwner: pid_t? {
        NSWorkspace.shared.menuBarOwningApplication?.processIdentifier
    }

    /// Recheck the live title before pressing: an app switch or a changed menu
    /// must not turn the captured click into an action on another title.
    @concurrent
    private static func openApplicationMenu(_ click: NativeApplicationMenuClick) async {
        guard !Task.isCancelled, !AXPrimitives.isTrackingOpenMenu(pid: click.owner) else { return }
        let app = AXUIElementCreateApplication(click.owner)
        AXUIElementSetMessagingTimeout(app, AXPrimitives.defaultMessagingTimeout)
        guard let bar = AXPrimitives.elementAttribute(app, kAXMenuBarAttribute),
              let title = AXPrimitives.children(of: bar).first(where: { AXPrimitives.frame(of: $0) == click.titleFrame }),
              await menuOwner == click.owner,
              !Task.isCancelled, !AXPrimitives.isTrackingOpenMenu(pid: click.owner)
        else { return }
        AXPrimitives.press(title)
    }

    private func activate(_ click: NativeOverflowClick, release: CGEvent) {
        let point = release.location
        let appKitPoint = release.unflippedLocation
        for panel in manager?.appState?.appearanceManager.overlayPanels ?? []
            where panel.owningScreen.displayID == click.display && panel.isOnActiveSpace
        {
            panel.followNativeOverflowClick(at: appKitPoint)
        }
        Task { [weak self] in
            let result = await AXPrimitives.pressMenuBarAgentOverflow(at: point, on: click.display, agentPID: click.agentPID)
            guard let self else { return }
            if manager?.isEnabled == true {
                click.replayIfNeeded(
                    after: result,
                    release: release,
                    currentAgentPID: AXPrimitives.menuBarAgentPID(),
                    placement: MenuBarItemAXProvider.placedNativeOverflowControl(at: point),
                    post: { event, pid in event.postToPid(pid) }
                )
            }
            switch result {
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
            await sampleTargets()
        }
    }
}
