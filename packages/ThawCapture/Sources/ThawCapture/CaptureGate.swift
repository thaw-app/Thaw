//
//  CaptureGate.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import os.lock
import ThawConcurrency

/// Holds back ScreenCaptureKit screenshots after one of them hangs.
///
/// A screenshot that never answers cannot be cancelled, and macOS can keep the recording indicator on for it even
/// after the app quits. Asking again right away only adds more of them.
final class CaptureGate: Sendable {
    private let pause = OSAllocatedUnfairLock(
        initialState: EscalatingPause(initial: .seconds(120), maximum: .seconds(480), resetAfter: .seconds(300))
    )

    /// What is left of the pause, or nil while screenshots may run.
    var remaining: Duration? {
        pause.withLock { $0.remaining(at: .now) }
    }

    /// Runs a screenshot, giving up on it and starting a pause once it takes longer than limit.
    func run<T: Sendable>(within limit: Duration, _ capture: @escaping @Sendable () async -> T?) async -> T? {
        guard remaining == nil else { return nil }
        return try? await screenshot(within: limit, capture)
    }

    /// Releases a cancelled caller promptly. The screenshot may still be
    /// running, so its own task keeps the deadline and records a hang.
    func screenshot<T: Sendable>(
        within limit: Duration,
        _ capture: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try Task.checkCancellation()
        let result = OneShotContinuation<T, any Error>()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                result.setContinuation(continuation)
                guard !Task.isCancelled else { return }
                Task {
                    do {
                        let image = try await withAbandoningTimeout(limit, operation: capture)
                        result.settle(.success(image))
                    } catch {
                        if error is TaskTimeoutError {
                            self.noteHang()
                        }
                        result.settle(.failure(error))
                    }
                }
            }
        } onCancel: {
            result.settle(.failure(CancellationError()))
        }
    }

    /// Waits for the helper's reply. The helper exits between uses, so the app keeps the pause for a hang it reports,
    /// even when the caller was cancelled before the reply came.
    func reply(
        within limit: Duration,
        _ request: @escaping @Sendable () async throws -> CaptureServiceReply
    ) async throws -> CaptureServiceReply {
        try await withAbandoningTimeout(limit) {
            let reply = try await request()
            if case .captureHung = reply.failure {
                self.noteHang()
            }
            return reply
        }
    }

    /// Several screenshots can hang together, and together they start one pause.
    func noteHang() {
        let length = pause.withLock { pause -> Duration? in
            let now = ContinuousClock.now
            guard pause.remaining(at: now) == nil else { return nil }
            return pause.start(at: now)
        }
        guard let length else { return }
        ScreenCapture.diagLog.error("A ScreenCaptureKit screenshot never answered; pausing them for \(length)")
    }
}
