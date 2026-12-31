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
        func makeTap(_ label: String, _ types: [CGEventType]) -> EventTap {
            EventTap(
                label: label, types: types, location: location, placement: .headInsertEventTap, option: .defaultTap
            ) { _, event in handler(event) }
        }
        self.init(clicks: makeTap(label, Self.clickTypes), drags: makeTap(label + "Drags", Self.heldTypes))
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
        if holdsPress {
            drags.ensureRunning()
        } else {
            drags.ensureValid()
        }
        return clicks.ensureRunning()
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
