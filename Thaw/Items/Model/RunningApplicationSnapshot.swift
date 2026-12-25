//
//  RunningApplicationSnapshot.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import os

nonisolated struct RunningApplicationSnapshot: Sendable, Equatable {
    let processIDs: Set<pid_t>
    /// The running apps' bundle IDs, with the process name of an app that has none.
    let bundleIdentifiers: Set<String>
    /// Each running process's bundle, for callers that need to know which app a process is.
    let bundleIdentifiersByPID: [pid_t: String]

    init(processIDs: Set<pid_t>, bundleIdentifiers: Set<String>, bundleIdentifiersByPID: [pid_t: String] = [:]) {
        self.processIDs = processIDs
        self.bundleIdentifiers = bundleIdentifiers
        self.bundleIdentifiersByPID = bundleIdentifiersByPID
    }

    @concurrent
    static func current(
        collect: @Sendable () -> Self = readSystem
    ) async -> Self {
        collect()
    }

    /// The process table as it is now, read on the caller's thread. For a caller that cannot wait.
    static func readSystem() -> Self {
        let applications = known.withLockUnchecked { known in
            let listed = NSWorkspace.shared.runningApplications.map { app in
                known[ObjectIdentifier(app)] ?? KnownApplication(app)
            }
            // One read before it finished launching can still lack its bundle ID, so it is asked again.
            known = Dictionary(
                listed.filter { $0.processID > 0 && $0.bundleIdentifier != nil }.map { (ObjectIdentifier($0.application), $0) },
                uniquingKeysWith: { first, _ in first }
            )
            return listed
        }.filter { isRunning($0.processID) }
        return Self(
            processIDs: Set(applications.map(\.processID)),
            bundleIdentifiers: Set(applications.compactMap(\.ownerName)),
            bundleIdentifiersByPID: Dictionary(
                applications.compactMap { app in app.bundleIdentifier.map { (app.processID, $0) } },
                uniquingKeysWith: { first, _ in first }
            )
        )
    }

    /// What never changes about a running app. Asking the app object again costs a round trip to the system each time.
    private struct KnownApplication {
        /// Kept so that no other app can take over its identity.
        let application: NSRunningApplication
        let processID: pid_t
        let bundleIdentifier: String?
        let ownerName: String?

        init(_ application: NSRunningApplication) {
            self.application = application
            processID = application.processIdentifier
            bundleIdentifier = application.bundleIdentifier
            ownerName = application.itemOwnerName
        }
    }

    private static let known = OSAllocatedUnfairLock(uncheckedState: [ObjectIdentifier: KnownApplication]())

    /// Asks the kernel only. False for a process that quit, also while its parent has not collected it yet.
    static func isRunning(_ processID: pid_t) -> Bool {
        guard processID > 0 else { return false }
        var info = proc_bsdshortinfo()
        let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
        return proc_pidinfo(processID, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size
    }
}
