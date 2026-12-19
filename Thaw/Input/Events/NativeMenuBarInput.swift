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

/// Keep the latest matching movement so a drag back to the press isn't replayed as a click.
nonisolated struct NativeMenuBarGesture {
    let press: CGEvent
    private(set) var drag: CGEvent?

    func matches(_ event: CGEvent) -> Bool {
        event.getIntegerValueField(.mouseEventNumber) == press.getIntegerValueField(.mouseEventNumber)
    }

    mutating func recordDrag(_ event: CGEvent) -> Bool {
        guard matches(event) else { return false }
        drag = event
        return true
    }

    func replay(release: CGEvent, to recipient: pid_t, post: (CGEvent, pid_t) -> Void) {
        guard let down = press.copy(), let up = release.copy() else { return }
        let movement = drag?.copy()
        guard drag == nil || movement != nil else { return }

        func send(_ event: CGEvent) {
            MenuBarEventReplay.mark(event)
            event.setTargetPID(recipient)
            post(event, recipient)
        }
        send(down)
        if let movement { send(movement) }
        send(up)
    }
}

nonisolated struct NativeOverflowClick {
    let display: CGDirectDisplayID
    let frame: CGRect
    let agentPID: pid_t
    private let targetPID: pid_t
    var gesture: NativeMenuBarGesture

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
        self.targetPID = targetPID
        gesture = NativeMenuBarGesture(press: press)
    }

    func shouldActivate(at point: CGPoint, managerEnabled: Bool) -> Bool {
        managerEnabled && gesture.drag == nil && frame.contains(point)
    }

    /// Cancellation, including a pause before release, has no AX result. Return the
    /// gesture to its original recipient. Only an unreadable lookup allows redirection
    /// to MenuBarAgent: a live miss overrides the cached chevron position.
    func replayIfNeeded(
        after result: MenuBarAgentWindow.OverflowPressResult?,
        release: CGEvent,
        currentAgentPID: @autoclosure () -> pid_t?,
        menuOwner: @autoclosure () -> pid_t?,
        placement: (CGPoint) -> (display: CGDirectDisplayID, frame: CGRect)?,
        post: (CGEvent, pid_t) -> Void
    ) {
        let recipient: pid_t
        if let result {
            guard result == .lookupUnavailable else { return }
            recipient = agentPID
        } else {
            guard targetPID == agentPID || targetPID == menuOwner() else { return }
            recipient = targetPID
        }
        let point = gesture.press.location
        guard let placement = placement(point), placement.display == display,
              placement.frame.contains(point), result == nil || placement.frame.contains(release.location),
              currentAgentPID() == agentPID
        else { return }
        gesture.replay(release: release, to: recipient, post: post)
    }
}

/// Keep the pair together so only a complete click can recover a title.
nonisolated struct NativeApplicationMenuClick {
    struct Title {
        let owner: pid_t
        let frame: CGRect
        let pressLocation: CGPoint

        func matches(_ frameAtPoint: @autoclosure () -> CGRect?, ownerAtPoint: pid_t?, release: CGPoint) -> Bool {
            guard ownerAtPoint == owner, let current = frameAtPoint(),
                  current.contains(pressLocation), current.contains(release)
            else { return false }
            return abs(current.minX - frame.minX) <= 1 && abs(current.minY - frame.minY) <= 1
                && abs(current.maxX - frame.maxX) <= 1 && abs(current.maxY - frame.maxY) <= 1
        }
    }

    let title: Title
    let needsRedirection: Bool
    var gesture: NativeMenuBarGesture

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
        title = Title(owner: owner, frame: frame, pressLocation: press.location)
        self.needsRedirection = needsRedirection
        gesture = NativeMenuBarGesture(press: press)
    }

    /// Replaying to an app that lost the bar can open its menu under the new app's titles.
    /// While the manager is off, the title is not opened here: an intercepted click goes back to its app.
    func finish(
        release: CGEvent, currentOwner: pid_t?, managerEnabled: Bool, ownerTerminated: Bool, post: (CGEvent, pid_t) -> Void
    ) -> Title? {
        guard !ownerTerminated, currentOwner == title.owner else { return nil }
        if managerEnabled, gesture.drag == nil, title.frame.contains(release.location) {
            return title
        }
        if needsRedirection {
            gesture.replay(release: release, to: title.owner, post: post)
        }
        return nil
    }
}

/// Recover clicks on notched displays using the native action of the control
/// under the pointer. Posting directly to MenuBarAgent can miss the same hit.
@MainActor
final class NativeMenuBarInput {
    private enum Click {
        case overflow(NativeOverflowClick)
        case application(NativeApplicationMenuClick, NSRunningApplication)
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
            guard click.gesture.recordDrag(event) else { return event }
            capturedClick = .overflow(click)
            return nil
        case .application(var click, let app):
            guard click.gesture.recordDrag(event) else { return event }
            capturedClick = .application(click, app)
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
        case let .application(click, _): return click.needsRedirection ? nil : event
        case nil: return event
        }
    }

    private func finish(_ click: Click, with release: CGEvent) -> Bool {
        switch click {
        case let .overflow(click):
            guard click.gesture.matches(release) else { return false }
            capturedClick = nil
            if click.shouldActivate(at: release.location, managerEnabled: manager?.isEnabled == true) {
                activate(click, release: release)
            } else {
                replay(click, release: release, after: nil)
            }
        case let .application(click, app):
            guard click.gesture.matches(release) else { return false }
            capturedClick = nil
            let point = release.location
            let redirected = click.needsRedirection
            if let title = click.finish(
                release: release,
                currentOwner: Self.menuOwner,
                managerEnabled: manager?.isEnabled == true,
                ownerTerminated: app.isTerminated,
                post: { event, pid in event.postToPid(pid) }
            ) {
                applicationRecovery = Task { [weak self] in
                    if !redirected {
                        // Let the mouse event reach MenuBarAgent before checking for its popup.
                        try? await Task.sleep(for: .milliseconds(90))
                    }
                    guard self?.manager?.isEnabled == true else { return }
                    await Self.openApplicationMenu(title, release: point)
                }
            }
            return redirected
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
              let app = NSWorkspace.shared.menuBarOwningApplication, !AXPrimitives.isOwnProcess(app.processIdentifier)
        else { return nil }
        let owner = app.processIdentifier
        guard let click = NativeApplicationMenuClick(
                  press: press,
                  owner: owner,
                  agentPID: AXPrimitives.menuBarAgentPID(),
                  titleFrame: manager.pointerAXCache.applicationMenuFrames(for: owner)?.first { $0.contains(point) },
                  isTrackingMenu: AXPrimitives.isTrackingOpenMenu(pid: owner)
              ),
              screen.isSystemMenuBarVisible()
        else { return nil }
        return .application(click, app)
    }

    private static var menuOwner: pid_t? {
        NSWorkspace.shared.menuBarOwningApplication?.processIdentifier
    }

    /// The previous app still exposes its menu tree after a switch. Hit-test the
    /// displayed title instead, away from the seams where two titles can overlap.
    @concurrent
    private static func openApplicationMenu(_ click: NativeApplicationMenuClick.Title, release: CGPoint) async {
        guard !Task.isCancelled, !AXPrimitives.isTrackingOpenMenu(pid: click.owner) else { return }
        let center = CGPoint(x: click.frame.midX, y: click.frame.midY)
        guard let title = AXHelpers.element(at: center),
              click.matches(AXHelpers.frame(for: title), ownerAtPoint: title.pid, release: release),
              AXHelpers.roleString(for: title) == kAXMenuBarItemRole,
              await menuOwner == click.owner,
              !Task.isCancelled, !AXPrimitives.isTrackingOpenMenu(pid: click.owner)
        else { return }
        AXHelpers.press(title)
    }

    private func replay(_ click: NativeOverflowClick, release: CGEvent, after result: MenuBarAgentWindow.OverflowPressResult?) {
        click.replayIfNeeded(
            after: result,
            release: release,
            currentAgentPID: AXPrimitives.menuBarAgentPID(),
            menuOwner: Self.menuOwner,
            placement: { MenuBarItemAXProvider.placedNativeOverflowControl(at: $0) },
            post: { event, pid in event.postToPid(pid) }
        )
    }

    private func activate(_ click: NativeOverflowClick, release: CGEvent) {
        let point = release.location
        for panel in manager?.appState?.appearanceManager.overlayPanels ?? []
            where panel.owningScreen.displayID == click.display && panel.isOnActiveSpace
        {
            panel.followNativeOverflowClick(at: point)
        }
        Task { [weak self] in
            let result = await AXPrimitives.pressMenuBarAgentOverflow(at: point, on: click.display, agentPID: click.agentPID)
            guard let self else { return }
            if manager?.isEnabled == true {
                replay(click, release: release, after: result)
            }
            switch result {
            case .pressed:
                // A second click can land on a newly exposed item before the next poll.
                await MenuBarItemAXProvider.refreshPlacedNativeOverflow(on: click.display)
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
