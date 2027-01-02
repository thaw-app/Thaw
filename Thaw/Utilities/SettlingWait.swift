//
//  SettlingWait.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import ThawConcurrency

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
        let resumer = OneShotContinuation<Void, Never>()
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                resumer.setContinuation(continuation)
                Task {
                    await task.value
                    resumer.settle(.success(()))
                }
            }
        } onCancel: {
            resumer.settle(.success(()))
        }
    }
}
