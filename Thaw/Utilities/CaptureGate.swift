//
//  CaptureGate.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import os.lock

/// Decides when a ScreenCaptureKit screenshot may run.
///
/// A capture over a full-screen app lights the screen recording indicator. One that never answers cannot be cancelled,
/// and macOS can keep the indicator on for it even after the app quits.
nonisolated final class CaptureGate: Sendable {
    /// What a display is showing.
    enum Scene {
        case desktop
        case fullscreen
        /// Moving between Spaces. The window server can still name the desktop while an app goes full screen.
        case changing
    }

    /// Space animations take well under a second. A display that never settles is captured anyway.
    static let settleChecks = 20
    static let settleInterval: Duration = .milliseconds(100)
    static let limit: Duration = .seconds(5)

    private static let diagLog = DiagLog(category: "CaptureGate")

    private let pause = OSAllocatedUnfairLock(
        initialState: EscalatingPause(initial: .seconds(120), maximum: .seconds(480), resetAfter: .seconds(300))
    )

    var isPaused: Bool {
        pause.withLock { $0.remaining(at: .now) != nil }
    }

    /// Waits for a Space change to end. False when the display shows a full-screen app or the caller was cancelled.
    static func settles(
        every interval: Duration = settleInterval,
        scene: @Sendable () -> Scene
    ) async -> Bool {
        for _ in 0 ..< settleChecks {
            switch scene() {
            case .desktop: return true
            case .fullscreen: return false
            case .changing: break
            }
            do {
                try await Task.sleep(for: interval)
            } catch {
                return false
            }
        }
        return scene() != .fullscreen
    }

    /// Runs a screenshot, giving up on it and starting a pause once it takes longer than limit.
    func run<T: Sendable>(within limit: Duration = limit, _ capture: @escaping @Sendable () async -> T?) async -> T? {
        guard !isPaused else { return nil }
        do {
            return try await withAbandoningTimeout(limit, operation: capture)
        } catch is TaskTimeoutError {
            noteHang()
            return nil
        } catch {
            return nil
        }
    }

    /// Several screenshots can hang together, and together they start one pause.
    private func noteHang() {
        let length = pause.withLock { pause -> Duration? in
            let now = ContinuousClock.now
            guard pause.remaining(at: now) == nil else { return nil }
            return pause.start(at: now)
        }
        guard let length else { return }
        Self.diagLog.error("A ScreenCaptureKit screenshot never answered; pausing them for \(length)")
    }
}
