//
//  EventTapPrivilege.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import ApplicationServices
import Combine
import CoreGraphics
import Foundation
import MenuBarModel
import notify
import Synchronization

nonisolated struct EventTapRecovery {
    static let timeoutWindow: Duration = .seconds(60)
    static let timeoutLimit = 2
    static let cooldown: Duration = .seconds(60)

    private var timeouts: [ContinuousClock.Instant] = []
    private var suspendedUntil: ContinuousClock.Instant?

    mutating func allowsReenable(afterTimeoutAt now: ContinuousClock.Instant, isTrusted: Bool) -> Bool {
        timeouts.removeAll { now - $0 > Self.timeoutWindow }
        timeouts.append(now)
        guard isTrusted else { return false }
        guard timeouts.count < Self.timeoutLimit else {
            timeouts.removeAll()
            suspendedUntil = now + Self.cooldown
            return false
        }
        return true
    }

    func isSuspended(at now: ContinuousClock.Instant) -> Bool {
        suspendedUntil.map { now < $0 } ?? false
    }
}

nonisolated enum EventTapPrivilege {
    private static let refused = Atomic<Bool>(false)
    private static let diagLog = DiagLog(category: "EventTap")

    static let changeNotice = "com.apple.tcc.access.changed"
    static let recheckDelays: [Duration] = [.zero, .milliseconds(250), .seconds(1)]

    static var isRefused: Bool {
        refused.load(ordering: .relaxed)
    }

    static func allowsFiltering(_ recovery: EventTapRecovery) -> Bool {
        !recovery.isSuspended(at: .now) && !isRefused && AXIsProcessTrusted()
    }

    static func onChange(
        of notice: String = changeNotice,
        delays: [Duration] = recheckDelays,
        _ handler: @escaping @MainActor () -> Void
    ) -> AnyCancellable {
        var token = NOTIFY_TOKEN_INVALID
        notify_register_dispatch(notice, &token, .main) { _ in
            Task { @MainActor in
                for delay in delays {
                    try? await Task.sleep(for: delay)
                    probe()
                    handler()
                }
            }
        }
        let registered = token
        return AnyCancellable { notify_cancel(registered) }
    }

    static func probe() {
        guard AXIsProcessTrusted() else {
            refused.store(false, ordering: .relaxed)
            return
        }
        let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .tailAppendEventTap,
            options: .defaultTap,
            eventsOfInterest: 0,
            callback: { _, _, event, _ in Unmanaged.passUnretained(event) },
            userInfo: nil
        )
        if let port {
            CGEvent.tapEnable(tap: port, enable: false)
            CFMachPortInvalidate(port)
        } else {
            diagLog.error("The window server refuses new event taps although AXIsProcessTrusted() is true")
        }
        refused.store(port == nil, ordering: .relaxed)
    }
}
