//
//  EventTapTrust.swift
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

/// Decides whether a tap may sit in the event stream as a filter.
///
/// Once a process loses Accessibility, the window server still routes events through its active
/// taps but refuses what they hand back, so every key press and click is dropped until the taps
/// are switched off. Listen-only taps hand nothing back and are never held to this.
nonisolated enum EventTapTrust {
    /// tccd posts this Darwin notification when any privacy permission changes. Apple doesn't document it.
    static let accessChangeNotice = "com.apple.tcc.access.changed"

    private static let diagLog = DiagLog(category: "EventTap")
    private static let accessChanges = Atomic<UInt64>(0)

    /// How many permission changes have been counted in this process.
    static var accessChangeCount: UInt64 {
        accessChanges.load(ordering: .relaxed)
    }

    /// Whether an active tap may filter: the process is trusted, and no permission has changed since
    /// the tap last asked the window server to open its port.
    ///
    /// AXIsProcessTrusted() can keep answering true in a running process after the permission is
    /// gone, so trust alone is not enough. A port opened after the change is one the window server
    /// accepted knowing the new state.
    static func permitsFiltering(isTrusted: Bool, openedAt: UInt64, changeCount: UInt64) -> Bool {
        isTrusted && openedAt == changeCount
    }

    static func noteAccessChange() {
        accessChanges.add(1, ordering: .relaxed)
    }

    /// Lapses every pass and calls handler when a privacy permission changes, then again after each
    /// later delay, since the notice can arrive before the window server acts on the change.
    ///
    /// A new notice restarts the delays, and cancelling the result stops them.
    static func onAccessChange(
        notice: String = accessChangeNotice,
        delays: [Duration] = [.zero, .milliseconds(250), .seconds(1)],
        _ handler: @escaping @MainActor () -> Void
    ) -> AnyCancellable {
        let rechecks = Rechecks()
        var token = NOTIFY_TOKEN_INVALID
        let status = notify_register_dispatch(notice, &token, .main) { _ in
            diagLog.info("A privacy permission changed, re-checking event taps (Accessibility trusted: \(AXIsProcessTrusted()))")
            rechecks.replace(with: Task { @MainActor in
                for delay in delays {
                    try? await Task.sleep(for: delay)
                    guard !Task.isCancelled else { return }
                    noteAccessChange()
                    handler()
                }
            })
        }
        if status != NOTIFY_STATUS_OK {
            diagLog.error("Could not watch \(notice) (status \(status)); taps are re-checked per event and by the health check only")
        }
        return AnyCancellable { [token] in
            notify_cancel(token)
            rechecks.replace(with: nil)
        }
    }

    /// What a tap holds from the last time its port was opened.
    final class Pass: Sendable {
        private let openedAt = Atomic<UInt64>(0)
        private let isTrusted: @Sendable () -> Bool

        init(isTrusted: @escaping @Sendable () -> Bool = { AXIsProcessTrusted() }) {
            self.isTrusted = isTrusted
        }

        /// Call just before asking the window server for a port. A change counted while the port opens
        /// then lapses the pass. Renewing once it is open would vouch for a port from before the change.
        func renew() {
            openedAt.store(EventTapTrust.accessChangeCount, ordering: .relaxed)
        }

        /// Whether a tap created with option may filter events now. Runs lapsed when it may not, so
        /// the caller can leave the stream in the same step.
        func holds(for option: CGEventTapOptions, otherwise lapsed: () -> Void = { /* Nothing to undo. */ }) -> Bool {
            let holds = option == .listenOnly || EventTapTrust.permitsFiltering(
                isTrusted: isTrusted(),
                openedAt: openedAt.load(ordering: .relaxed),
                changeCount: EventTapTrust.accessChangeCount
            )
            if !holds {
                lapsed()
            }
            return holds
        }
    }

    /// The delayed re-checks still to run for the latest notice.
    private final class Rechecks: Sendable {
        private let task = Mutex<Task<Void, Never>?>(nil)

        func replace(with next: Task<Void, Never>?) {
            task.withLock { current in
                current?.cancel()
                current = next
            }
        }
    }
}
