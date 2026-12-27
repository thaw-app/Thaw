//
//  RunningApplicationsWatch.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The running apps, read once for everyone and again when one starts or quits. NSWorkspace's launch
/// and termination notifications skip apps without a Dock icon, which most menu bar apps are, so this
/// observes runningApplications.
///
/// What counts as running is RunningApplicationSnapshot's rule. A caller that must not act on an app
/// that quit a moment ago reads that directly instead.
@MainActor
final class RunningApplications {
    static let shared = RunningApplications()

    typealias Reading = (snapshot: RunningApplicationSnapshot, applications: [pid_t: NSRunningApplication])

    private let read: @MainActor () -> Reading
    private let isRunning: (pid_t) -> Bool
    private var roster: RunningApplicationRoster
    private var byProcessID: [pid_t: NSRunningApplication] {
        didSet { listed = Self.inOrder(byProcessID) }
    }

    private var listed: [NSRunningApplication]
    private var observation: AnyObject?
    private var watches: [WeakWatch] = []

    private struct WeakWatch {
        weak var watch: RunningApplicationsWatch?
    }

    /// observe returns a token that keeps the observation alive.
    init(
        read: @escaping @MainActor () -> Reading = { RunningApplicationSnapshot.readWithApplications() },
        isRunning: @escaping (pid_t) -> Bool = { RunningApplicationSnapshot.isRunning($0) },
        observe: @MainActor (@escaping @MainActor @Sendable () -> Void) -> AnyObject? = RunningApplications.observeSystem
    ) {
        self.read = read
        self.isRunning = isRunning
        let reading = read()
        roster = RunningApplicationRoster(running: reading.snapshot)
        byProcessID = reading.applications
        listed = Self.inOrder(reading.applications)
        observation = observe { [weak self] in self?.readAgain() }
    }

    /// Without an app that quit since the last read.
    var applications: [NSRunningApplication] {
        listed.filter { !$0.isTerminated }
    }

    var current: RunningApplicationSnapshot {
        roster.running
    }

    /// The running processes of the apps with these bundle IDs.
    func applications(ofApps bundleIDs: Set<String>) -> [NSRunningApplication] {
        current.processIDs(ofApps: bundleIDs).compactMap { byProcessID[$0] }
    }

    /// Reads again when a process listed here is gone, for an app that quit without a change to the list.
    func readAgainIfOutdated() {
        guard !current.processIDs.allSatisfy(isRunning) else { return }
        readAgain()
    }

    fileprivate func add(_ watch: RunningApplicationsWatch) {
        watches.removeAll { $0.watch == nil }
        watches.append(WeakWatch(watch: watch))
    }

    private func readAgain() {
        let before = byProcessID
        let reading = read()
        let change = roster.update(to: reading.snapshot)
        byProcessID = reading.applications
        guard !change.launched.isEmpty || !change.terminated.isEmpty else { return }
        let apps = RunningApplicationsWatch.Change(
            launched: change.launched.compactMap { reading.applications[$0] },
            terminated: change.terminated.compactMap { before[$0] }
        )
        for entry in watches {
            entry.watch?.onChange(apps)
        }
    }

    private static func inOrder(_ applications: [pid_t: NSRunningApplication]) -> [NSRunningApplication] {
        applications.sorted { $0.key < $1.key }.map(\.value)
    }

    static func observeSystem(_ changed: @escaping @MainActor @Sendable () -> Void) -> AnyObject? {
        NSWorkspace.shared.observe(\.runningApplications) { _, _ in
            Task { @MainActor in changed() }
        }
    }
}

/// Reports the apps that start and quit for as long as it is kept.
@MainActor
final class RunningApplicationsWatch {
    struct Change {
        var launched: [NSRunningApplication]
        var terminated: [NSRunningApplication]
    }

    fileprivate let onChange: @MainActor (Change) -> Void

    init(in applications: RunningApplications = .shared, onChange: @escaping @MainActor (Change) -> Void) {
        self.onChange = onChange
        applications.add(self)
    }
}

/// Which processes a new read adds and drops, leaving out second copies of an app: copies started
/// beside one already running. They own no items and usually quit at once.
///
/// A copy that outlives the process it started beside is the app from then on, so its quit counts.
nonisolated struct RunningApplicationRoster {
    private(set) var running: RunningApplicationSnapshot
    private var secondCopies = Set<pid_t>()

    init(running: RunningApplicationSnapshot) {
        self.running = running
    }

    mutating func update(to latest: RunningApplicationSnapshot) -> (launched: [pid_t], terminated: [pid_t]) {
        let previous = running
        running = latest
        let launched = latest.processIDs.subtracting(previous.processIDs)
        let terminated = previous.processIDs.subtracting(latest.processIDs)

        let alreadyRunning = Set(previous.processIDs.intersection(latest.processIDs).compactMap { latest.bundleIdentifiersByPID[$0] })
        let copies = launched.filter { latest.bundleIdentifiersByPID[$0].map(alreadyRunning.contains) == true }
        let stillRunning = Set(latest.bundleIdentifiersByPID.values)
        let ignored = terminated.intersection(secondCopies).filter { previous.bundleIdentifiersByPID[$0].map(stillRunning.contains) == true }

        secondCopies = secondCopies.union(copies).intersection(latest.processIDs)
        let originals = Set(latest.processIDs.subtracting(secondCopies).compactMap { latest.bundleIdentifiersByPID[$0] })
        secondCopies = secondCopies.filter { latest.bundleIdentifiersByPID[$0].map(originals.contains) == true }
        return (launched.subtracting(copies).sorted(), terminated.subtracting(ignored).sorted())
    }
}
