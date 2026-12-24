//
//  SystemExtraStandIns.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit
import ThawConcurrency

// MARK: - Stand-in

/// A Thaw-owned status item that takes the place of an Apple menu extra Thaw
/// has removed natively, or, for the Space indicator, adds one macOS lacks.
///
/// Each runs from its own bundle in Contents/Library/Extras because macOS 27
/// conceals per bundle; inside Thaw it could not be hidden apart from Thaw.
enum SystemExtraStandIn: String, CaseIterable {
    case focus
    case timeMachine = "timemachine"
    case timer
    case airDrop = "airdrop"
    case nowPlaying = "nowplaying"
    case userSwitcher = "user"
    case textInput = "textinput"
    case space
    case wiFi = "wifi"
    case bluetooth
    case sound

    init(_ item: SystemExtraItem) {
        switch item {
        case .timeMachine: self = .timeMachine
        case .timer: self = .timer
        case .textInput: self = .textInput
        }
    }

    var bundleIdentifier: String {
        "\(ThawMenuBarIdentity.bundleIdentifier).extra.\(rawValue)"
    }

    /// The autosave name must match ExtraRole.autosaveName in ThawExtraHelper.
    private var names: (autosave: String, bundle: String) {
        switch self {
        case .focus: ("Thaw.Extra.Focus", "Thaw Focus")
        case .timeMachine: ("Thaw.Extra.TimeMachine", "Thaw Time Machine")
        case .timer: ("Thaw.Extra.Timer", "Thaw Timer")
        case .airDrop: ("Thaw.Extra.AirDrop", "Thaw AirDrop")
        case .nowPlaying: ("Thaw.Extra.NowPlaying", "Thaw Now Playing")
        case .userSwitcher: ("Thaw.Extra.UserSwitcher", "Thaw User Switcher")
        case .textInput: ("Thaw.Extra.TextInput", "Thaw Text Input")
        case .space: ("Thaw.Extra.Space", "Thaw Space")
        case .wiFi: ("Thaw.Extra.WiFi", "Thaw Wi-Fi")
        case .bluetooth: ("Thaw.Extra.Bluetooth", "Thaw Bluetooth")
        case .sound: ("Thaw.Extra.Sound", "Thaw Sound")
        }
    }

    /// The persistent identifier the stand-in's item gets in the layout.
    var itemIdentifier: String {
        "\(bundleIdentifier):\(names.autosave)"
    }

    /// Whether a bundle identifier belongs to one of this app's stand-ins.
    static nonisolated func owns(bundleIdentifier: String?, parent: String = ThawMenuBarIdentity.bundleIdentifier) -> Bool {
        guard let bundleIdentifier else { return false }
        return allCases.contains { bundleIdentifier == "\(parent).extra.\($0.rawValue)" }
    }

    /// The processes left once this app's running stand-ins and the user's own items are taken out.
    static func removingStandIns(from pids: Set<pid_t>) -> Set<pid_t> {
        pids.filter {
            let bundleIdentifier = NSRunningApplication(processIdentifier: $0)?.bundleIdentifier
            return !owns(bundleIdentifier: bundleIdentifier) && !CustomItemSlot.owns(bundleIdentifier: bundleIdentifier)
        }
    }

    var bundleURL: URL {
        Bundle.main.bundleURL.appending(path: "Contents/Library/Extras/\(names.bundle).app")
    }

    /// The order with identifier right after original, or nil when the order
    /// already holds identifier or lacks original and so should stay as it is.
    static nonisolated func orderPlacing(_ identifier: String, after original: String, in order: [String]) -> [String]? {
        guard !order.contains(identifier), let originalIndex = order.firstIndex(of: original) else { return nil }
        var placed = order
        placed.insert(identifier, at: originalIndex + 1)
        return placed
    }
}

extension SystemExtraStandIn: ExtraHelperBundle {
    var logName: String {
        "\(rawValue) stand-in"
    }

    func didLaunch() {
        if self == .textInput {
            CharacterViewerRelay.shared.start()
        }
    }

    func willStop() {
        if self == .textInput {
            CharacterViewerRelay.shared.stop()
        }
    }
}

// MARK: - Spacing restart

/// Lets the spacing change reach the helper launchers without either owning the other.
@MainActor
enum StandInSpacingRestart {
    static weak var launcher: SystemExtraStandInLauncher?
    static weak var customItemLauncher: ExtraHelperLauncher<CustomItemSlot>?

    static func run() async {
        await launcher?.restartRunning()
        await customItemLauncher?.restartRunning()
    }
}

// MARK: - Launcher

/// The parts of a running stand-in the launcher uses: NSRunningApplication outside tests.
protocol StandInProcess: AnyObject {
    var isTerminated: Bool { get }
    var processIdentifier: pid_t { get }
    @discardableResult func terminate() -> Bool
    @discardableResult func forceTerminate() -> Bool
    /// Calls exited when the process ends; the returned closure stops watching.
    func watchTermination(_ exited: @escaping @Sendable (pid_t) -> Void) -> () -> Void
}

extension StandInProcess {
    /// Asks the process to quit and waits up to timeout for it to end; cancellation doesn't cut the wait short.
    func terminateAndWait(
        upTo timeout: Duration,
        now: () -> ContinuousClock.Instant = { .now },
        sleep: (Duration) async -> Void
    ) async -> Bool {
        terminate()
        _ = await pollUntil(every: .milliseconds(50), deadline: now() + timeout, now: now, sleep: sleep) { isTerminated }
        return isTerminated
    }
}

extension NSRunningApplication: StandInProcess {
    func watchTermination(_ exited: @escaping @Sendable (pid_t) -> Void) -> () -> Void {
        let observation = observe(\.isTerminated, options: [.new]) { app, _ in
            guard app.isTerminated else { return }
            exited(app.processIdentifier)
        }
        return observation.invalidate
    }
}

/// Where the launcher finds, lists and opens stand-in apps, so tests start and stop none.
struct StandInSystem {
    var bundleExists: (URL) -> Bool = { FileManager.default.fileExists(atPath: $0.path) }
    var running: (String) -> [any StandInProcess] = { NSRunningApplication.runningApplications(withBundleIdentifier: $0) }
    var open: (URL, NSWorkspace.OpenConfiguration) async throws -> any StandInProcess = {
        try await NSWorkspace.shared.openApplication(at: $0, configuration: $1)
    }
}

typealias SystemExtraStandInLauncher = ExtraHelperLauncher<SystemExtraStandIn>

extension ExtraHelperLauncher: SystemExtraReplacementProviding where Helper == SystemExtraStandIn {
    func publish(item: SystemExtraItem, canonicalIdentifier: String, section: MenuBarSectionName) async throws {
        try await launch(SystemExtraStandIn(item), replacing: canonicalIdentifier, in: section)
    }

    func remove(item: SystemExtraItem) {
        stop(SystemExtraStandIn(item))
    }
}

/// Starts and stops helper bundles, and gives each the original's place in
/// the layout before it first appears.
///
/// Assigned before launch, or it flashes into the visible bar and is filed as
/// a new arrival.
@MainActor
final class ExtraHelperLauncher<Helper: ExtraHelperBundle> {
    weak var controller: (any StandInSectionControlling)?
    /// Records an identifier as seen, so the stand-in is not routed to the
    /// new-items section instead of the original's slot.
    var markKnown: ((String) -> Void)?
    /// Called when a stand-in exits too often to start again, so its original can come back.
    var onGaveUp: ((Helper) -> Void)?
    /// Stand-ins given a section of their own. Only these have a section worth
    /// mirroring back onto their original.
    private(set) var placed: Set<Helper> = []
    private let log: DiagLog
    /// Stand-ins that should be running, each watched so one that exits on its
    /// own is started again. The app is held for as long as it is observed:
    /// KVO on a released NSRunningApplication crashes.
    private var watched: [Helper: (app: any StandInProcess, stopWatching: () -> Void)] = [:]
    /// Stand-ins launched and not stopped since. An open still waiting on the system when its
    /// stand-in is turned off checks this afterwards and quits what it started.
    private(set) var wanted: Set<Helper> = []
    /// Recent restarts per stand-in, so one that cannot stay up is not
    /// relaunched forever.
    private var restarts: [Helper: [ContinuousClock.Instant]] = [:]
    /// Counts launches per stand-in, so an open that fails after a newer launch leaves that one alone.
    private var launchCounts: [Helper: Int] = [:]
    private let system: StandInSystem
    /// The clock the restart window and the quit wait are measured on; tests pass one that only moves when they say.
    private let now: () -> ContinuousClock.Instant
    private let sleep: (Duration) async -> Void

    init(
        system: StandInSystem = StandInSystem(),
        logCategory: String = "SystemExtraStandIn",
        now: @escaping () -> ContinuousClock.Instant = { .now },
        sleep: @escaping (Duration) async -> Void = { try? await Task.sleep(for: $0) }
    ) {
        self.system = system
        log = DiagLog(category: logCategory)
        self.now = now
        self.sleep = sleep
    }

    func launch(
        _ standIn: Helper,
        replacing original: String,
        in section: MenuBarSectionName
    ) async throws {
        guard system.bundleExists(standIn.bundleURL) else {
            throw SystemExtraTakeoverError.replacementUnavailable
        }
        markKnown?(MenuBarItemTag.canonicalPersistentIdentifier(standIn.itemIdentifier))
        wanted.insert(standIn)
        place(standIn, after: original, in: section)
        let launchCount = launchCounts[standIn, default: 0] + 1
        launchCounts[standIn] = launchCount
        do {
            try await open(standIn)
        } catch {
            // Turned off since, or a newer launch owns it: the caller has moved on, so it hears nothing.
            guard launchCounts[standIn] == launchCount, wanted.contains(standIn) else {
                log.info("\(standIn.logName) open failed after it was turned off or launched again")
                return
            }
            // Not placed, or the original would be kept hidden for a stand-in that never ran.
            wanted.remove(standIn)
            placed.remove(standIn)
            throw error
        }
        // Turned off while it started: open quit it, so nothing should listen for it.
        if wanted.contains(standIn) {
            standIn.didLaunch()
        }
        log.info("launched \(standIn.logName) in \(section.rawValue)")
    }

    func stop(_ standIn: Helper) {
        standIn.willStop()
        wanted.remove(standIn)
        placed.remove(standIn)
        watched[standIn]?.stopWatching()
        watched[standIn] = nil
        for app in system.running(standIn.bundleIdentifier) {
            app.terminate()
        }
    }

    /// Restarts every running stand-in: macOS reads menu bar spacing only when an app starts.
    /// A plain reopen would drop the parent argument, so they restart from here.
    func restartRunning() async {
        for (standIn, entry) in watched {
            entry.stopWatching()
            watched[standIn] = nil
            if await !entry.app.terminateAndWait(upTo: HelperRestarts.quitTimeout, now: now, sleep: sleep) {
                entry.app.forceTerminate()
            }
            let launchCount = launchCounts[standIn]
            do {
                try await open(standIn)
                log.info("restarted \(standIn.logName)")
            } catch {
                log.error("\(standIn.logName) restart failed: \(error.localizedDescription)")
                giveUpUnlessRelaunched(standIn, since: launchCount)
            }
        }
    }

    /// Starts the stand-in, or adopts the instance already running, and
    /// watches it.
    ///
    /// After a Thaw relaunch macOS may hand back the dying previous instance;
    /// the watch restarts it when it exits.
    private func open(_ standIn: Helper) async throws {
        guard wanted.contains(standIn) else { return }
        let app: any StandInProcess
        if let running = system.running(standIn.bundleIdentifier).first(where: { !$0.isTerminated }) {
            app = running
        } else {
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            configuration.addsToRecentItems = false
            configuration.promptsUserIfNeeded = false
            // The stand-in exits when this process does. Naming the process rather
            // than the bundle keeps it from latching onto an instance mid-quit.
            configuration.arguments = ["--parent-pid", String(ProcessInfo.processInfo.processIdentifier)]
            app = try await system.open(standIn.bundleURL, configuration)
        }
        guard wanted.contains(standIn) else {
            log.info("\(standIn.logName) was turned off while it started; quitting it")
            app.terminate()
            return
        }
        let stopWatching = app.watchTermination { [weak self] pid in
            Task { @MainActor in self?.standInExited(standIn, pid: pid) }
        }
        // Two opens can overlap, and an app freed while it is still observed crashes Thaw later.
        watched[standIn]?.stopWatching()
        watched[standIn] = (app, stopWatching)
        if app.isTerminated {
            standInExited(standIn, pid: app.processIdentifier)
        }
    }

    private func standInExited(_ standIn: Helper, pid: pid_t) {
        guard let entry = watched[standIn], entry.app.processIdentifier == pid else { return }
        entry.stopWatching()
        watched[standIn] = nil
        let exitedAt = now()
        let recent = (restarts[standIn] ?? []).filter { $0.duration(to: exitedAt) < HelperRestarts.window }
        guard recent.count < HelperRestarts.limit else {
            log.error("\(standIn.logName) keeps exiting; not starting it again")
            onGaveUp?(standIn)
            return
        }
        restarts[standIn] = recent + [exitedAt]
        log.info("\(standIn.logName) (pid \(pid)) exited; starting it again")
        let launchCount = launchCounts[standIn]
        Task { [weak self] in
            do {
                try await self?.open(standIn)
            } catch {
                self?.log.error("\(standIn.logName) restart failed: \(error.localizedDescription)")
                self?.giveUpUnlessRelaunched(standIn, since: launchCount)
            }
        }
    }

    /// A restart that fails after the stand-in was turned off, or launched again, leaves the newer state alone.
    private func giveUpUnlessRelaunched(_ standIn: Helper, since launchCount: Int?) {
        guard wanted.contains(standIn), launchCounts[standIn] == launchCount else { return }
        onGaveUp?(standIn)
    }

    /// Puts the stand-in in section, right after the original when the
    /// original is in that section's order, so it takes the original's slot.
    /// A stand-in the user has already placed elsewhere stays there.
    private func place(_ standIn: Helper, after original: String, in section: MenuBarSectionName) {
        guard let controller else { return }
        let identifier = MenuBarItemTag.canonicalPersistentIdentifier(standIn.itemIdentifier)
        if controller.authoredSection(for: identifier) != section {
            controller.setSection(section, identifier: identifier)
        }
        placed.insert(standIn)
        let canonicalOriginal = MenuBarItemTag.canonicalPersistentIdentifier(original)
        guard let order = SystemExtraStandIn.orderPlacing(
            identifier, after: canonicalOriginal, in: controller.sectionItemOrder[section] ?? []
        ) else {
            return
        }
        controller.setSectionOrder(order, for: section)
    }
}
