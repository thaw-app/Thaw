//
//  SettlingWait.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import os.lock

/// Waits out a settling period that a later settle can replace with a new task.
@MainActor
enum SettlingWait {
    /// Follows the settling task through replacements. Returns when the settle ends, when the awaited task
    /// finished and nothing replaced it, or when the caller is cancelled.
    static func follow(isSettling: () -> Bool, currentTask: () -> Task<Void, Never>?) async {
        while !Task.isCancelled, isSettling(), let task = currentTask() {
            await finished(task)
            guard currentTask() != task else { return }
        }
    }

    /// Returns when the task finishes or the caller is cancelled, leaving the task running.
    /// `task.value` alone would keep a cancelled caller waiting for the whole settle.
    private static func finished(_ task: Task<Void, Never>) async {
        let resumer = OnceResumer()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                resumer.arm(continuation)
                Task {
                    await task.value
                    resumer.resume()
                }
            }
        } onCancel: {
            resumer.resume()
        }
    }
}

/// Resumes a continuation exactly once, whether the resume comes before or after it is armed.
private nonisolated final class OnceResumer: Sendable {
    private enum State {
        case pending
        case armed(CheckedContinuation<Void, Never>)
        case resumed
    }

    private let state = OSAllocatedUnfairLock(initialState: State.pending)

    func arm(_ continuation: CheckedContinuation<Void, Never>) {
        let resumeNow = state.withLock { state in
            if case .resumed = state { return true }
            state = .armed(continuation)
            return false
        }
        if resumeNow {
            continuation.resume()
        }
    }

    func resume() {
        let continuation = state.withLock { state -> CheckedContinuation<Void, Never>? in
            defer { state = .resumed }
            if case let .armed(continuation) = state { return continuation }
            return nil
        }
        continuation?.resume()
    }
}
