//
//  ThawBarEventMonitor.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// AppKit event monitors installed all or nothing, and removed on stop() or when this goes away.
/// The bar keeps its own, so it needs nothing from the app that hosts it.
final class ThawBarEventMonitor {
    private static let diagLog = DiagLog(category: "EventMonitor")

    /// Opaque tokens AppKit hands back, one per installed monitor. Empty when installing failed.
    private var tokens: [Any] = []

    private init() {}

    isolated deinit {
        stop()
    }

    /// Watches this app's events and every other app's. The local handler can swallow an event by returning nil.
    static func universal(
        _ mask: NSEvent.EventTypeMask,
        local: @escaping (NSEvent) -> NSEvent?,
        global: @escaping (NSEvent) -> Void
    ) -> ThawBarEventMonitor {
        let monitor = ThawBarEventMonitor()
        monitor.install(mask, local: local, global: global)
        return monitor
    }

    /// Watches other apps' events, which it can only observe.
    static func global(_ mask: NSEvent.EventTypeMask, _ handler: @escaping (NSEvent) -> Void) -> ThawBarEventMonitor {
        let monitor = ThawBarEventMonitor()
        monitor.install(mask, local: nil, global: handler)
        return monitor
    }

    func stop() {
        let installed = tokens
        tokens = []
        for token in installed {
            NSEvent.removeMonitor(token)
        }
    }

    private func install(_ mask: NSEvent.EventTypeMask, local: ((NSEvent) -> NSEvent?)?, global: ((NSEvent) -> Void)?) {
        var installed: [Any] = []
        if let local {
            // The weak check turns a monitor AppKit still holds after this is gone into a pass-through.
            let token = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
                guard self != nil else {
                    return event
                }
                return local(event)
            }
            guard let token else {
                Self.diagLog.error("Failed to create local event monitor for mask \(mask.rawValue)")
                return
            }
            installed.append(token)
        }
        if let global {
            let token = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
                guard self != nil else {
                    return
                }
                global(event)
            }
            guard let token else {
                Self.diagLog.error("Failed to create global event monitor for mask \(mask.rawValue)")
                // Never leave half a universal monitor behind.
                for token in installed {
                    NSEvent.removeMonitor(token)
                }
                return
            }
            installed.append(token)
        }
        tokens = installed
    }
}
