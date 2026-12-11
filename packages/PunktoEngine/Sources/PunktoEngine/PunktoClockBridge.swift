//
//  PunktoClockBridge.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit

/// Lets a Clock click open Notification Center under Full hiding, as Thaw's HIDEventManager does:
/// the click is held back, then sent on while the restriction is lifted.
@MainActor
public final class PunktoClockBridge {
    /// The calls on the section controller the bridge makes.
    public struct Restriction {
        /// Whether the restriction is held, so a Clock click can't open the panel by itself.
        public var isHeld: () -> Bool
        /// Whether an item is in the visible section.
        public var isVisible: (MenuBarModel.MenuBarItem) -> Bool
        /// Lifts the restriction; false when it can't be lifted.
        public var lift: () -> Bool
        /// Puts the restriction back.
        public var restore: () -> Void

        public init(
            isHeld: @escaping () -> Bool,
            isVisible: @escaping (MenuBarModel.MenuBarItem) -> Bool,
            lift: @escaping () -> Bool,
            restore: @escaping () -> Void
        ) {
            self.isHeld = isHeld
            self.isVisible = isVisible
            self.lift = lift
            self.restore = restore
        }

        /// The restriction a section controller holds, lifted for every item, as Thaw lifts it.
        public static func of(_ controller: RuntimeSectionController) -> Restriction {
            Restriction(
                isHeld: { controller.shouldBridgeClockActivation },
                isVisible: { controller.section(for: $0) == .visible },
                lift: { controller.beginClockActivationBridge(scope: .global) },
                restore: { controller.endClockActivationBridge() }
            )
        }
    }

    private let restriction: Restriction
    private let items: () -> [MenuBarItem]
    private let isAllowed: () -> Bool
    private let readBands: () -> [CGRect]
    private var input = NotificationCenterInputState()
    private var bands: [CGRect]?
    private var observers: [any NSObjectProtocol] = []
    private let panelPresenting: (() -> Bool)?
    private let defaults: UserDefaults
    private lazy var activation: NotificationCenterActivation = {
        let activate: (NotificationCenterActivation.Request) async -> Void = { [weak self] in await self?.perform($0) }
        guard let panelPresenting else { return NotificationCenterActivation(activate: activate) }
        return NotificationCenterActivation(activate: activate, panelPresenting: panelPresenting)
    }()

    /// Made the first time bridging is allowed.
    private var tap: EventTap?

    /// - Parameters:
    ///   - items: The last read of the bar, where the Clock is found.
    ///   - isAllowed: Whether Punkto hides with Full and Thaw isn't running.
    public convenience init(
        restriction: Restriction,
        items: @escaping () -> [MenuBarModel.MenuBarItem],
        isAllowed: @escaping () -> Bool
    ) {
        self.init(restriction: restriction, items: items, isAllowed: isAllowed, bands: SystemClockHitTest.menuBarBands)
    }

    init(
        restriction: Restriction,
        items: @escaping () -> [MenuBarItem],
        isAllowed: @escaping () -> Bool,
        bands: @escaping () -> [CGRect],
        panelPresenting: (() -> Bool)? = nil,
        defaults: UserDefaults = .standard
    ) {
        self.restriction = restriction
        self.items = items
        self.isAllowed = isAllowed
        readBands = bands
        self.panelPresenting = panelPresenting
        self.defaults = defaults
    }

    /// Brings the tap up while bridging is allowed and down otherwise. A press already held back
    /// keeps it up, so its release isn't lost.
    public func synchronize() {
        if isAllowed() || input.hasClockPress {
            observeDisplaysIfNeeded()
            let tap = tap ?? makeTap()
            self.tap = tap
            if tap.ensureValid(), !tap.isEnabled {
                tap.enable()
            }
        } else if let tap, tap.isEnabled {
            tap.disable()
        }
    }

    private func makeTap() -> EventTap {
        EventTap(
            label: "punktoClockActivationTap",
            types: [.leftMouseDown, .leftMouseUp, .leftMouseDragged],
            location: .sessionEventTap,
            placement: .headInsertEventTap,
            option: .defaultTap
        ) { [weak self] _, event in
            guard let self else { return event }
            return handle(event)
        }
    }

    /// Claims a physical Clock click while the restriction is held: the pair is consumed here and
    /// the click replayed once the restriction is lifted.
    func handle(_ event: CGEvent) -> CGEvent? {
        guard !NotificationCenterEventReplay.isReplay(event) else { return event }

        if event.type == .leftMouseDragged, input.hasClockPress {
            input.dragClockPress(to: event.location)
            return nil
        }
        if event.type == .leftMouseUp, input.hasClockPress {
            finishPress(at: event.location)
            return nil
        }
        guard event.type == .leftMouseDown else { return event }
        input.discardClockPress()
        guard isAllowed() else { return event }
        guard restriction.isHeld() || activation.isBusy else { return event }
        guard NotificationCenterActivation.isBridgeEnabled(in: defaults) || activation.isBusy else { return event }
        guard let clock = SystemClockHitTest.systemClockItem(at: event.location, in: items(), menuBarBands: currentBands()),
              restriction.isVisible(clock)
        else { return event }
        guard activation.isBusy || !activation.isPanelPresenting else { return event }
        // Lifted at mouse-down, so the completed click replays with no added settle.
        // A press that can't be lifted passes through untouched.
        let lease = activation.prepareLease(
            begin: { [weak self] in self?.liftRestriction() ?? .unavailable },
            restore: { [weak self] in self?.restoreRestriction() }
        )
        guard lease != .unavailable else { return event }
        input.beginClockPress(at: event.location, bounds: clock.bounds)
        return nil
    }

    /// A completed press replays as a click; one dragged off the Clock, or released after Thaw
    /// started, gives back its lift.
    private func finishPress(at location: CGPoint) {
        if let point = input.endClockPress(at: location), isAllowed() {
            activation.enqueue(.clock(point))
        } else {
            activation.abandonPress()
        }
        // A held press kept the tap up; check it again now the release is in.
        Task { [weak self] in self?.synchronize() }
    }

    private func perform(_ request: NotificationCenterActivation.Request) async {
        // Punkto bridges only the Clock; Thaw also bridges the system shortcut.
        guard case let .clock(point) = request else { return }
        let events = NotificationCenterEventReplay.clockClick(at: point)
        guard !events.isEmpty else { return }
        await activation.replay(
            begin: { [restriction] in
                guard restriction.isHeld() else { return .notRequired }
                return self.liftRestriction()
            },
            restore: { [weak self] in self?.restoreRestriction() },
            send: {
                for event in events {
                    event.post(tap: .cghidEventTap)
                }
            },
            restoreOnceTaken: true
        )
    }

    private func liftRestriction() -> NotificationCenterActivation.Lease {
        restriction.lift() ? .acquired : .unavailable
    }

    private func restoreRestriction() {
        restriction.restore()
    }

    private func currentBands() -> [CGRect] {
        if let bands { return bands }
        let read = readBands()
        bands = read
        return read
    }

    /// Displays and fullscreen Spaces change which strips can take a Clock click.
    private func observeDisplaysIfNeeded() {
        guard observers.isEmpty else { return }
        let screens = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                NSScreen.invalidateMenuBarGeometryCache()
                self?.bands = nil
            }
        }
        let spaces = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.bands = nil
            }
        }
        observers = [screens, spaces]
    }
}
