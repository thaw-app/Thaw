//
//  PunktoClockBridge.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import PlatformRuntimeKit

/// Thaw's Clock bridge from HIDEventManager+NotificationCenter, for Punkto.
@MainActor
public final class PunktoClockBridge {
    public struct Restriction {
        public var isHeld: () -> Bool
        public var isVisible: (MenuBarModel.MenuBarItem) -> Bool
        public var lift: () -> Bool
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

        /// Lifted globally, as Thaw lifts it.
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
    private let accessNotice: String
    private var accessWatch: AnyCancellable?
    private lazy var activation: NotificationCenterActivation = {
        let activate: (NotificationCenterActivation.Request) async -> Void = { [weak self] in await self?.perform($0) }
        guard let panelPresenting else { return NotificationCenterActivation(activate: activate) }
        return NotificationCenterActivation(activate: activate, panelPresenting: panelPresenting)
    }()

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
        defaults: UserDefaults = .standard,
        accessNotice: String = EventTapTrust.accessChangeNotice
    ) {
        self.restriction = restriction
        self.items = items
        self.isAllowed = isAllowed
        readBands = bands
        self.panelPresenting = panelPresenting
        self.defaults = defaults
        self.accessNotice = accessNotice
    }

    /// A press already held back keeps the tap up, so its release isn't lost.
    public func synchronize() {
        accessWatch = accessWatch ?? EventTapTrust.onAccessChange(notice: accessNotice) { [weak self] in self?.synchronize() }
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

    func handle(_ event: CGEvent) -> CGEvent? {
        guard !MenuBarEventReplay.isReplay(event) else { return event }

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
        guard isAllowed(), ClockBridgeAvailability.bridgesPress(flags: event.flags) else { return event }
        guard restriction.isHeld() || activation.isBusy else { return event }
        guard NotificationCenterActivation.isBridgeEnabled(in: defaults) || activation.isBusy else { return event }
        guard let clock = SystemClockHitTest.systemClockItem(at: event.location, in: items(), menuBarBands: currentBands()),
              restriction.isVisible(clock)
        else { return event }
        guard activation.isBusy || !activation.isPanelPresenting else { return event }
        // Lifted at mouse-down, so the completed click replays with no added settle.
        let lease = activation.prepareLease(
            begin: { [weak self] in self?.liftRestriction() ?? .unavailable },
            restore: { [weak self] in self?.restoreRestriction() }
        )
        guard lease != .unavailable else { return event }
        input.beginClockPress(at: event.location, bounds: clock.bounds)
        return nil
    }

    /// Thaw, if it started since the press, bridges the Clock itself.
    private func finishPress(at location: CGPoint) {
        if let point = input.endClockPress(at: location), isAllowed() {
            activation.enqueue(.clock(point))
        } else {
            activation.abandonPress()
        }
        // The press may have been all that kept the tap up.
        Task { [weak self] in self?.synchronize() }
    }

    private func perform(_ request: NotificationCenterActivation.Request) async {
        // Punkto bridges only the Clock; Thaw also bridges the system shortcut.
        guard case let .clock(point) = request else { return }
        let events = MenuBarEventReplay.clockClick(at: point)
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
