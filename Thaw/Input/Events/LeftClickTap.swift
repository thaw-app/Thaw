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
        func makeTap(_ label: String, _ types: [CGEventType], _ handler: @escaping @MainActor (CGEvent) -> CGEvent?) -> EventTap {
            EventTap(
                label: label, types: types, location: location, placement: .headInsertEventTap, option: .defaultTap
            ) { _, event in handler(event) }
        }
        let drags = makeTap(label + "Drags", Self.heldTypes, handler)
        let clicks = makeTap(label, Self.clickTypes) { event in
            Self.filter(event, canHoldPress: drags.ensureValid(), handler: handler)
        }
        self.init(clicks: clicks, drags: drags)
    }

    /// A press goes straight to macOS while its drags could not be held back with it.
    static func filter(_ event: CGEvent, canHoldPress: @autoclosure () -> Bool, handler: (CGEvent) -> CGEvent?) -> CGEvent? {
        guard event.type != .leftMouseDown || canHoldPress() else { return event }
        return handler(event)
    }

    var isEnabled: Bool {
        clicks.isEnabled
    }

    /// Whether a press is being held back, so its drags have to be too.
    var holdsPress = false {
        didSet {
            guard holdsPress != oldValue else { return }
            if holdsPress {
                drags.ensureRunning()
            } else {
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
