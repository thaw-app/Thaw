//
//  SingleInstanceGuard.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Keeps a second copy of an app from managing the menu bar next to the first. When another copy
/// holds the instance lock or runs, the person chooses which one to keep, and this copy either quits
/// or stops the other and goes on. Each app supplies its lock, its decision and its prompt.
@MainActor
public enum SingleInstanceGuard {
    public enum Choice: Sendable {
        case quitThisCopy
        case quitOtherCopies
    }

    /// The live effects, swapped out in tests.
    public struct Actions {
        public var ask: ([SingleInstanceRule.RunningProcess]) -> Choice
        public var stop: ([SingleInstanceRule.RunningProcess]) -> Bool
        /// Waits a few seconds for the lock to come free and reports whether this copy took it.
        public var retakeLock: () -> Bool
        public var reportFailure: ([SingleInstanceRule.RunningProcess]) -> Void
        public var quitThisCopy: () -> Void

        public init(
            ask: @escaping ([SingleInstanceRule.RunningProcess]) -> Choice,
            stop: @escaping ([SingleInstanceRule.RunningProcess]) -> Bool,
            retakeLock: @escaping () -> Bool,
            reportFailure: @escaping ([SingleInstanceRule.RunningProcess]) -> Void,
            quitThisCopy: @escaping () -> Void
        ) {
            self.ask = ask
            self.stop = stop
            self.retakeLock = retakeLock
            self.reportFailure = reportFailure
            self.quitThisCopy = quitThisCopy
        }
    }

    /// Waits counted in polls a tenth of a second apart: for a copy to quit on its own, after a forced
    /// quit, for the lock after the other copy quit, and for the copy a restart replaces to exit.
    public static let gracefulPolls = 50
    public static let forcedPolls = 20
    public static let lockPolls = 50
    public static let relaunchPolls = 100

    private static let diagLog = DiagLog(category: "SingleInstanceGuard")

    /// Carries out a decision. Returns true when this copy goes on launching.
    public static func resolve(_ decision: SingleInstanceRule.Decision, actions: Actions) -> Bool {
        guard case let .ask(others, lockHeldElsewhere) = decision else { return true }
        diagLog.info(
            "Another copy is running: \(others.map(\.displayName).joined(separator: ", ")), lock held elsewhere: \(lockHeldElsewhere)"
        )
        switch actions.ask(others) {
        case .quitThisCopy:
            actions.quitThisCopy()
            return false
        case .quitOtherCopies:
            let stopped = others.isEmpty || actions.stop(others)
            guard stopped, !lockHeldElsewhere || actions.retakeLock() else {
                actions.reportFailure(others)
                actions.quitThisCopy()
                return false
            }
            return true
        }
    }

    /// Asks each copy to quit, forces the ones still running after the grace period, and reports whether
    /// all of them exited.
    public static func stop(
        _ processes: [pid_t],
        terminate: (pid_t) -> Void,
        forceTerminate: (pid_t) -> Void,
        isRunning: (pid_t) -> Bool,
        pause: () -> Void
    ) -> Bool {
        let allExited = { !processes.contains(where: isRunning) }
        processes.forEach(terminate)
        guard !poll(gracefulPolls, pause: pause, until: allExited) else { return true }
        processes.filter(isRunning).forEach(forceTerminate)
        return poll(forcedPolls, pause: pause, until: allExited)
    }

    /// Tries the lock until it is no longer held by another process, at most `polls` more times.
    public static func waitForLock(
        polls: Int,
        pause: () -> Void,
        attempt: () -> SingleInstanceRule.LockState
    ) -> SingleInstanceRule.LockState {
        var state = attempt()
        for _ in 0 ..< polls where state == .heldElsewhere {
            pause()
            state = attempt()
        }
        return state
    }

    /// Checks `done`, then pauses and checks again up to `polls` times. Reports whether it came true.
    private static func poll(_ polls: Int, pause: () -> Void, until done: () -> Bool) -> Bool {
        if done() { return true }
        for _ in 0 ..< polls {
            pause()
            if done() { return true }
        }
        return false
    }

    public nonisolated static func pause() {
        usleep(100_000)
    }

    public static func runningProcesses() -> [SingleInstanceRule.RunningProcess] {
        NSWorkspace.shared.runningApplications.map { app in
            let entry = ProcessTable.entry(for: app.processIdentifier)
            return SingleInstanceRule.RunningProcess(
                processIdentifier: app.processIdentifier,
                parentProcessIdentifier: entry?.parentProcessIdentifier,
                bundleIdentifier: app.bundleIdentifier,
                localizedName: app.localizedName,
                isTerminated: app.isTerminated || (entry?.isZombie ?? false)
            )
        }
    }
}

public extension SingleInstanceGuard.Actions {
    /// The live effects around an app's own lock, prompt and failure alert.
    @MainActor
    static func live(
        lock: InstanceLock,
        ask: @escaping ([SingleInstanceRule.RunningProcess]) -> SingleInstanceGuard.Choice,
        reportFailure: @escaping ([SingleInstanceRule.RunningProcess]) -> Void
    ) -> Self {
        Self(
            ask: ask,
            stop: { processes in
                SingleInstanceGuard.stop(
                    processes.map(\.processIdentifier),
                    terminate: { NSRunningApplication(processIdentifier: $0)?.terminate() },
                    forceTerminate: { NSRunningApplication(processIdentifier: $0)?.forceTerminate() },
                    isRunning: ProcessTable.isRunning,
                    pause: SingleInstanceGuard.pause
                )
            },
            retakeLock: {
                SingleInstanceGuard.waitForLock(
                    polls: SingleInstanceGuard.lockPolls,
                    pause: SingleInstanceGuard.pause,
                    attempt: lock.tryAcquire
                ) != .heldElsewhere
            },
            reportFailure: reportFailure,
            quitThisCopy: { exit(EXIT_SUCCESS) }
        )
    }
}
