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
/// app a fresh switch. What it added is journaled, so turning the setting off puts the user's own choices back.
/// After a run's first pass, and each pass that switched something off, `rehide` runs a moment later: the indicator has become a plain icon by
/// then, and Native hiding puts it away.
///
/// Nothing is switched off on the stored choice alone, which anything running as the user can
/// set. It takes the picked file or Full Disk Access, and the go-ahead, which only the switch in
/// Thaw's settings puts on record (OverrideIndicatorQuiet.consentKey).
@MainActor
final class OverrideIndicatorQuieter {
    static let standard = OverrideIndicatorQuieter()
    static let chosenKey = "HideOverrideIndicator"
    static let journalKey = "OverrideIndicatorSwitchedOff"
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
    var rehide: @MainActor (_ force: Bool) -> Void = { _ in /* Not set yet. */ }

    /// Puts the indicator's icon back in the section it was in before `rehide` moved it. Set by the
    /// app; nothing until then.
    var putBack: @MainActor () -> Void = { /* Not set yet. */ }

    private let defaults: UserDefaults
    private let readList: () -> [String]
    private let writeList: ([String]) async -> Bool
    private let candidates: @MainActor () async -> Set<String>
    private let hasAccess: @MainActor () -> Bool
    let hasConsent: () -> Bool
    private let writeConsent: (Bool) async -> Bool
    private let rehideDelay: Duration
    /// False in the settings process. It reads the same stored choice into its own settings, and a
    /// second quieter there would write the list and the journal alongside the app's.
    private let keepsSwitches: Bool
    /// Whether app launches, new grants and switches flipped by hand run a pass too. Off, only start,
    /// the recheck and callers do.
    private let watchesSystem: Bool
    private var launches: RunningApplicationsWatch?
    private var grantsWatch: (any DispatchSourceFileSystemObject)?
    private var observesSwitches = false
    /// The list this quieter last wrote; a change notification for that list is its own echo.
    private var lastWritten: [String]?
    /// Bumped by start, so a pass left over from an earlier run can tell it was stopped meanwhile.
    private var run = 0
    /// Whether this run got past the access and the go-ahead yet. The first pass that does forces a rehide.
    private var hasPassed = false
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
        hasAccess: @escaping @MainActor () -> Bool = { OverrideIndicatorQuiet.canWriteSwitches() },
        hasConsent: @escaping () -> Bool = OverrideIndicatorQuiet.hasConsent,
        writeConsent: @escaping (Bool) async -> Bool = OverrideIndicatorQuiet.writeConsent,
        rehideDelay: Duration = OverrideIndicatorQuieter.rehideDelay,
        keepsSwitches: Bool = !SettingsProcessApp.isRequested,
        watchesSystem: Bool = true
    ) {
        self.defaults = defaults
        self.readList = readList
        self.writeList = writeList
        self.candidates = candidates
        self.hasAccess = hasAccess
        self.hasConsent = hasConsent
        self.writeConsent = writeConsent
        self.rehideDelay = rehideDelay
        self.keepsSwitches = keepsSwitches
        self.watchesSystem = watchesSystem
    }

    deinit {
        // stop() removes the observer; this covers an instance dropped while running.
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }

    /// The switch in Thaw's settings. Turning it on is the person's go-ahead, which is put on
    /// record before the first pass; turning it off puts the switches and the icon back and takes
    /// the go-ahead off the record.
    func choose(_ on: Bool) {
        defaults.set(on, forKey: Self.chosenKey)
        if on {
            start(recordingConsent: true)
        } else {
            stop(restoring: true)
        }
    }

    /// At launch: starts the quieter when the stored choice is on and the go-ahead is on record,
    /// and returns whether the setting is on. A stored choice without the go-ahead was not made in
    /// Thaw's settings, and reads as off.
    func resume() -> Bool {
        guard defaults.bool(forKey: Self.chosenKey) else { return false }
        guard hasConsent() else {
            Self.log.notice("the stored choice to hide the override indicator has no go-ahead on record; left off")
            return false
        }
        start()
        return true
    }

    /// The entries this quieter added and has not put back.
    private(set) var journal: [String] {
        get { defaults.stringArray(forKey: Self.journalKey) ?? [] }
        set { defaults.set(newValue, forKey: Self.journalKey) }
    }

    /// Where the icon was before `rehide` first moved it, for `putBack`.
    var sectionsBefore: OverrideIndicatorSectionsBefore {
        OverrideIndicatorSectionsBefore(defaults: defaults)
    }

    func start(recordingConsent: Bool = false) {
        guard keepsSwitches, !isRunning else { return }
        isRunning = true
        run += 1
        let run = run
        hasPassed = false
        Task {
            if recordingConsent {
                await recordConsent(ofRun: run)
            }
            await pass(ofRun: run)
        }
        if watchesSystem {
            launches = RunningApplicationsWatch { [weak self] change in
                guard !change.launched.isEmpty else { return }
                Task { @MainActor in await self?.pass(ofRun: run) }
            }
            watchGrants()
            observeSwitches()
        }
        recheck = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.recheckInterval)
                guard !Task.isCancelled, let self else { return }
                if watchesSystem, grantsWatch == nil {
                    watchGrants()
                }
                await pass(ofRun: run)
            }
        }
    }

    /// Stops, and with restoring puts back the switches this quieter turned off and the icon it moved.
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
            putBack()
            Task {
                await restore()
                await withdrawConsent()
            }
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
        // app. The grant cannot, and neither can the go-ahead the switch in settings recorded.
        guard hasAccess() else {
            Self.log.debug("no access to the switches file; the Live Activity switches are left alone")
            return 0
        }
        guard hasConsent() else {
            Self.log.debug("no go-ahead on record; the Live Activity switches are left alone")
            return 0
        }
        let candidates = await candidates()
        // Read after the candidates, so nothing waits between this read and the write.
        let plan = OverrideIndicatorQuiet.switchedOff(current: readList(), candidates: candidates)
        // The icon can come back on its own (macOS re-creates it), so every pass puts it away again;
        // without a write that costs nothing when the icon is already where it belongs.
        scheduleRehide(force: !hasPassed)
        hasPassed = true
        guard !plan.added.isEmpty else { return 0 }
        // Journaled before the write, and flushed: were Thaw to quit between the two, the switches
        // would be off with no record, and the next launch would take them for the person's own.
        // Journaled even when stopped meanwhile: the restore a stop asks for is queued behind this
        // pass and reads the journal after it.
        let journaled = Set(journal)
        journal = journaled.union(plan.added).sorted()
        defaults.synchronize()
        guard await writeList(plan.list) else {
            // A write that failed to check out may still have landed; what is on the list stays journaled.
            journal = journaled.union(Set(plan.added).intersection(readList())).sorted()
            Self.log.error("could not write the Live Activity switches")
            return 0
        }
        lastWritten = plan.list
        Self.log.info("switched Live Activities off for \(plan.added.count) app(s)")
        scheduleRehide(force: true)
        return plan.added.count
    }

    /// Puts the go-ahead on record for the run the switch in settings just started. A run stopped
    /// before its turn records nothing: the stop withdraws it.
    private func recordConsent(ofRun scheduledRun: Int) async {
        await inTurn {
            guard self.isRunning, self.run == scheduledRun, !self.hasConsent() else { return }
            if await !self.writeConsent(true) {
                Self.log.error("could not put the go-ahead on record; the Live Activity switches are left alone")
            }
        }
    }

    /// Takes the go-ahead off the record once the setting is off, so a stored choice set from
    /// outside the app finds nothing that arms it. Turned on again before its turn came, it stays.
    private func withdrawConsent() async {
        await inTurn {
            guard !self.isRunning, !self.defaults.bool(forKey: Self.chosenKey), self.hasConsent() else { return }
            if await !self.writeConsent(false) {
                Self.log.error("could not take the go-ahead off the record; tried again at launch and when Settings comes forward")
            }
        }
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

    /// Tries again what turning the setting off could not write: the restore, which leaves the
    /// journal naming switches that are still off while the setting is, and the go-ahead, which
    /// stays on record. The usual cause is the access taken away before the setting was
    /// turned off, so this is called at launch and when Settings comes forward.
    func retryPendingRestore() {
        guard keepsSwitches, !isRunning, hasAccess(), !journal.isEmpty || hasConsent() else { return }
        Task {
            await restore()
            await withdrawConsent()
        }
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

extension OverrideIndicatorQuieter {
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
}
