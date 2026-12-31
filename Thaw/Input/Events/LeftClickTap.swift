//
//  LeftClickTap.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// What LeftClickTap needs of an event tap. The tests stand in for one, as a real tap needs Accessibility.
@MainActor
protocol EventFilter: EventMonitorProtocol {
    var isEnabled: Bool { get }
    @discardableResult
    func ensureValid() -> Bool
    func invalidate()
}

extension EventTap: EventFilter {}

/// Hands a press to a handler from start to end, or not at all. A press goes straight
/// to macOS when its drags could not be held back with it.
@MainActor
final class PressGate {
    private var passesPress = false

    func filter(_ event: CGEvent, canHoldPress: @autoclosure () -> Bool, handler: (CGEvent) -> CGEvent?) -> CGEvent? {
        guard !MenuBarEventReplay.isReplay(event) else { return event }
        if event.type == .leftMouseDown { passesPress = !canHoldPress() }
        guard passesPress else { return handler(event) }
        // Without this, a handler still holding an older press could swallow this one's release.
        if event.type == .leftMouseUp { passesPress = false }
        return event
    }
}

/// Filters left clicks, and drags only while a click is held back. Every event a
/// filter sees waits for Thaw's main thread, so an idle filter leaves drags alone.
@MainActor
final class LeftClickTap {
    static let clickTypes: [CGEventType] = [.leftMouseDown, .leftMouseUp]
    static let heldTypes: [CGEventType] = [.leftMouseDragged]

    private let clicks: any EventFilter
    /// Opened up front, so the press that needs it only has to switch it on.
    private let drags: any EventFilter

    init(clicks: any EventFilter, drags: any EventFilter) {
        self.clicks = clicks
        self.drags = drags
    }

    convenience init(label: String, location: EventTap.Location, handler: @escaping @MainActor (CGEvent) -> CGEvent?) {
        let gate = PressGate()
        func makeTap(_ label: String, _ types: [CGEventType], canHoldPress: @escaping @MainActor () -> Bool) -> EventTap {
            EventTap(
                label: label, types: types, location: location, placement: .headInsertEventTap, option: .defaultTap
            ) { _, event in gate.filter(event, canHoldPress: canHoldPress(), handler: handler) }
        }
        let drags = makeTap(label + "Drags", Self.heldTypes) { true }
        self.init(clicks: makeTap(label, Self.clickTypes) { drags.ensureValid() }, drags: drags)
    }

    var isEnabled: Bool {
        clicks.isEnabled
    }

    /// Whether a press is being held back, so its drags have to be too.
    var holdsPress = false {
        didSet {
            if holdsPress {
                drags.ensureRunning()
            } else if oldValue {
                drags.stop()
            }
        }
    }

    @discardableResult
    func ensureRunning() -> Bool {
        let canHoldPress = holdsPress ? drags.ensureRunning() : drags.ensureValid()
        return clicks.ensureRunning() && canHoldPress
    }

    func stop() {
        holdsPress = false
        clicks.stop()
    }

    func invalidate() {
        clicks.invalidate()
        drags.invalidate()
    }
}
