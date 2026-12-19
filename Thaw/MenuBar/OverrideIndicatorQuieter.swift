//
//  OverrideIndicatorQuieter.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation
import MenuBarModel

/// Keeps every client's Live Activity switch off while the setting is on: at start, when an app
/// opens (read from runningApplications, since NSWorkspace's launch notification skips apps
/// without a Dock icon, which menu bar apps are), when macOS grants the override to something new
/// (the grants database changes), when a switch is flipped back on in System Settings (it posts the
/// same notification the agent listens for), and every few minutes, since macOS gives a reinstalled
/// app a fresh switch. What it added
/// is journaled, so turning the setting off puts the user's own choices back. After each pass that
/// switched something off, `rehide` runs a moment later: the indicator has become a plain icon by
/// then, and Native hiding puts it away.
@MainActor
final class OverrideIndicatorQuieter {
    static let standard = OverrideIndicatorQuieter()
    static let chosenKey = "HideOverrideIndicator"
    private static let journalKey = "OverrideIndicatorSwitchedOff"
    private static let log = DiagLog(category: "OverrideIndicatorQuieter")
    /// A reinstalled app comes back with its switch on; a pass this often catches it.
    static let recheckInterval: Duration = .seconds(300)
    /// How long the agent takes to replace the Live Activity with the icon after the switches change.
    static let rehideDelay: Duration = .seconds(2)
    /// A grant is several writes to the database; one pass after they settle.
    static let grantsSettle: Duration = .milliseconds(500)

    /// Puts the indicator's icon away once it is one. Set by the app; nothing until then. `force`
    /// says a switch was just written, so Native hiding is applied afresh even when the icon's
    /// section already reads Always Hidden: the kit may have given up on it as a Live Activity.
    var rehide: @MainActor (_ force: Bool) -> Void = { _ in }

    private let defaults: UserDefaults
    private let readList: () -> [String]
    private let writeList: ([String]) async -> Bool
    private let candidates: @MainActor () async -> Set<String>
    private let hasAccess: () -> Bool
    private let rehideDelay: Duration
    /// False in the settings process. It reads the same stored choice into its own settings, and a
    /// second quieter there would write the list and the journal alongside the app's.
    private let keepsSwitches: Bool
    private var launches: RunningApplicationsWatch?
    private var grantsWatch: (any DispatchSourceFileSystemObject)?
    private var observesSwitches = false
    /// The list this quieter last wrote; a change notification for that list is its own echo.
    private var lastWritten: [String]?
    /// Bumped by start, so a pass left over from an earlier run can tell it was stopped meanwhile.
    private var run = 0
    /// The pass or restore queued last. Each reads the list, writes it and journals what it did, so
    /// they run one at a time: two interleaved would journal against a list the other has changed.
    private var lastWork: Task<Void, Never>?
    private var recheck: Task<Void, Never>?
    private var grantsPass: Task<Void, Never>?
    private var rehideTask: Task<Void, Never>?
    private(set) var isRunning = false

    init(
        defaults: UserDefaults = MenuBarEngineDefaults.store,
        readList: @escaping () -> [String] = OverrideIndicatorQuiet.readList,
        writeList: @escaping ([String]) async -> Bool = OverrideIndicatorQuiet.writeList,
        candidates: @escaping @MainActor () async -> Set<String> = OverrideIndicatorQuiet.candidates,
        hasAccess: @escaping () -> Bool = OverrideIndicatorQuiet.hasFullDiskAccess,
        rehideDelay: Duration = OverrideIndicatorQuieter.rehideDelay,
        keepsSwitches: Bool = !SettingsProcessApp.isRequested
    ) {
        self.defaults = defaults
        self.readList = readList
        self.writeList = writeList
        self.candidates = candidates
        self.hasAccess = hasAccess
        self.rehideDelay = rehideDelay
        self.keepsSwitches = keepsSwitches
    }

    deinit {
        // stop() removes the observer; this covers an instance dropped while running.
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }

    /// Whether the setting is on.
    static var isChosen: Bool {
        MenuBarEngineDefaults.store.bool(forKey: chosenKey)
    }

    /// Turns the setting on or off, and the shared quieter with it.
    static func choose(_ on: Bool) {
        MenuBarEngineDefaults.store.set(on, forKey: chosenKey)
        if on {
            standard.start()
        } else {
            standard.stop(restoring: true)
        }
    }

    /// The entries this quieter added and has not put back.
    private(set) var journal: [String] {
        get { defaults.stringArray(forKey: Self.journalKey) ?? [] }
        set { defaults.set(newValue, forKey: Self.journalKey) }
    }

    func start() {
        guard keepsSwitches, !isRunning else { return }
        isRunning = true
        run += 1
        let run = run
        Task { await pass(ofRun: run) }
        scheduleRehide(force: true)
        launches = RunningApplicationsWatch { [weak self] change in
            guard !change.launched.isEmpty else { return }
            Task { @MainActor in await self?.pass(ofRun: run) }
        }
        watchGrants()
        observeSwitches()
        recheck = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.recheckInterval)
                guard !Task.isCancelled, let self else { return }
                if grantsWatch == nil {
                    watchGrants()
                }
                await pass(ofRun: run)
            }
        }
    }

    /// Stops, and with restoring puts back the switches this quieter turned off.
    func stop(restoring: Bool) {
        guard isRunning else { return }
        isRunning = false
        launches = nil
        grantsWatch?.cancel()
        grantsWatch = nil
        if observesSwitches {
            CFNotificationCenterRemoveObserver(
                CFNotificationCenterGetDarwinNotifyCenter(),
                Unmanaged.passUnretained(self).toOpaque(),
                CFNotificationName(OverrideIndicatorQuiet.changedNotification as CFString),
                nil
            )
            observesSwitches = false
        }
        recheck?.cancel()
        recheck = nil
        grantsPass?.cancel()
        grantsPass = nil
        rehideTask?.cancel()
        rehideTask = nil
        if restoring {
            Task { await restore() }
        }
    }

    /// Switches off every candidate not on the list yet, while running: stopped, the switches are
    /// the user's again. Returns how many it switched off.
    @discardableResult
    func pass() async -> Int {
        await inTurn { self.isRunning ? await self.switchOffCandidates() : 0 }
    }

    /// A pass the run numbered `scheduledRun` asked for. Stopping does not reach a pass already
    /// queued, so it checks for itself, once its turn comes, that its run is still the one going.
    private func pass(ofRun scheduledRun: Int) async {
        await inTurn {
            guard self.isRunning, self.run == scheduledRun else { return }
            _ = await self.switchOffCandidates()
        }
    }

    /// Runs `work` after the pass or restore queued before it.
    private func inTurn<Outcome: Sendable>(_ work: @escaping @MainActor () async -> Outcome) async -> Outcome {
        let previous = lastWork
        let task = Task {
            await previous?.value
            return await work()
        }
        lastWork = Task { _ = await task.value }
        return await task.value
    }

    private func switchOffCandidates() async -> Int {
        // The setting alone does not arm the write: the stored value can be set from outside the
        // app, the grant cannot.
        guard hasAccess() else {
            Self.log.debug("no Full Disk Access; the Live Activity switches are left alone")
            return 0
        }
        let candidates = await candidates()
        // Read after the candidates, so nothing waits between this read and the write.
        let plan = OverrideIndicatorQuiet.switchedOff(current: readList(), candidates: candidates)
        // The icon can come back on its own (macOS re-creates it), so every pass puts it away again;
        // without a write that costs nothing when the icon is already where it belongs.
        scheduleRehide(force: false)
        guard !plan.added.isEmpty else { return 0 }
        guard await writeList(plan.list) else {
            Self.log.error("could not write the Live Activity switches")
            return 0
        }
        // Journaled even when stopped meanwhile: the switches are off, and the restore a stop asks
        // for is queued behind this pass and reads the journal after it.
        lastWritten = plan.list
        journal = Array(Set(journal).union(plan.added)).sorted()
        Self.log.info("switched Live Activities off for \(plan.added.count) app(s)")
        Self.log.debug("switched off: \(plan.added.joined(separator: ", "))")
        scheduleRehide(force: true)
        return plan.added.count
    }

    /// Whether the list on disk is the one this quieter wrote last, so a change notification for it
    /// is the echo of that write and not a switch flipped by hand.
    func isEchoOfOwnWrite() -> Bool {
        lastWritten.map { readList() == $0 } ?? false
    }

    /// Puts back the switches this quieter turned off. Returns how many.
    @discardableResult
    func restore() async -> Int {
        await inTurn { await self.putSwitchesBack() }
    }

    /// Tries again a restore that could not write, which leaves the journal naming switches that
    /// are still off while the setting is. The usual cause is Full Disk Access taken away before
    /// the setting was turned off, so this is called at launch and when Settings comes forward.
    func retryPendingRestore() {
        guard keepsSwitches, !isRunning, !journal.isEmpty, hasAccess() else { return }
        Task { await restore() }
    }

    private func putSwitchesBack() async -> Int {
        // Started again while this waited its turn: the switches stay off, and stay journaled.
        guard !isRunning else { return 0 }
        let added = Set(journal)
        guard !added.isEmpty else { return 0 }
        let list = OverrideIndicatorQuiet.restored(current: readList(), added: added)
        guard await writeList(list) else {
            Self.log.error("could not put the Live Activity switches back")
            return 0
        }
        lastWritten = list
        journal = []
        Self.log.info("put the Live Activity switches back for \(added.count) app(s)")
        return added.count
    }

    /// Runs a pass when System Settings posts that the switches changed, so a switch flipped back on
    /// by hand is off again within the second. The quieter's own writes post the same notification;
    /// one that finds the list as this quieter last wrote it is that echo and is skipped.
    private func observeSwitches() {
        guard !observesSwitches else { return }
        observesSwitches = true
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                // passUnretained above, so takeUnretainedValue() here.
                let quieter = Unmanaged<OverrideIndicatorQuieter>.fromOpaque(observer).takeUnretainedValue()
                Task { @MainActor in
                    guard quieter.isRunning, !quieter.isEchoOfOwnWrite() else { return }
                    await quieter.pass(ofRun: quieter.run)
                }
            },
            OverrideIndicatorQuiet.changedNotification as CFString,
            nil,
            .deliverImmediately
        )
    }

    /// Runs a pass when the grants database changes: a new grant is the moment a new client can
    /// light the indicator. The file is opened read-only; the source only hears about writes. A
    /// grant is several writes, so the pass waits for them to settle; a replaced file is watched anew.
    private func watchGrants() {
        let fd = open(OverrideIndicatorQuiet.grantsDatabaseURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .extend, .rename, .delete], queue: .main)
        source.setEventHandler { [weak self, weak source] in
            guard let self else { return }
            if let source, !source.data.isDisjoint(with: [.rename, .delete]) {
                grantsWatch?.cancel()
                grantsWatch = nil
            }
            grantsPass?.cancel()
            grantsPass = Task { [weak self] in
                try? await Task.sleep(for: Self.grantsSettle)
                guard !Task.isCancelled, let self, isRunning else { return }
                if grantsWatch == nil {
                    watchGrants()
                }
                await pass(ofRun: run)
            }
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        grantsWatch = source
    }

    /// A forced rehide starts the wait over, since a switch was just written. An unforced one
    /// leaves a pending rehide alone: that one does at least as much, and replacing it would drop
    /// the force a write asked for.
    private func scheduleRehide(force: Bool) {
        guard force || rehideTask == nil else { return }
        rehideTask?.cancel()
        rehideTask = Task { [weak self, rehideDelay] in
            try? await Task.sleep(for: rehideDelay)
            guard !Task.isCancelled, let self else { return }
            rehideTask = nil
            guard isRunning else { return }
            rehide(force)
        }
    }
}
