//
//  SettingsProcessHost.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Runs Settings in a process of its own, so its memory goes away when the window closes.
/// On unless SettingsInOwnProcess is turned off; the process reads the app's pipe and ends with the app.
@MainActor
final class SettingsProcessHost {
    /// A started settings process, as the host sees it.
    nonisolated struct Child {
        var processIdentifier: pid_t
        var isRunning: () -> Bool
        var fromChild: FileHandle
        var toChild: FileHandle
    }

    /// Starts the process with these arguments and calls the handler with its status once it ends.
    typealias Launch = @MainActor (_ arguments: [String], _ onEnd: @escaping @Sendable (Int32) -> Void) throws -> Child

    private let app: AppSide
    private let isEnabledNow: @MainActor () -> Bool
    private let launchChild: Launch
    private var child: Child?
    /// Counts the launches, so a process that ends after another has started is not taken for it.
    private var generation = 0
    private var link: SettingsLinkEndpoint?
    /// The pane asked for last, and when the process started.
    private var requested: (pane: String, launchedAt: ContinuousClock.Instant)?
    /// A process that fails this soon after its launch may never have shown its window.
    private let startupGrace: Duration
    /// Whether messages still reach the settings process.
    var isLinked: Bool {
        link != nil
    }

    private var updatesWatch: Task<Void, Never>?
    private var statusWatches = [Task<Void, Never>]()
    /// Waits for the app's window to become key; a later window or the process ending cancels it.
    private var shownInAppWait: Task<Void, Never>?
    private let diagLog = DiagLog(category: "SettingsProcessHost")
    /// Where the settings process's window was when it handed a pane over, for the app's window to open there.
    private var handedOverFrame: CGRect?

    init(
        app: AppSide,
        isEnabled: @escaping @MainActor () -> Bool = { SettingsProcessHost.isEnabledInDefaults() },
        startupGrace: Duration = .seconds(5),
        launch: @escaping Launch = SettingsProcessHost.launchExecutable
    ) {
        self.app = app
        isEnabledNow = isEnabled
        self.startupGrace = startupGrace
        launchChild = launch
    }

    /// Never in the settings process itself, which shows its own windows, nor in a unit-test run.
    static func isEnabledInDefaults(environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        isEnabled(
            settingOn: Defaults.bool(forKey: .settingsInOwnProcess),
            isSettingsProcess: SettingsProcessApp.isRequested,
            isTestHost: TestHosting.isActive(environment: environment)
        )
    }

    /// Shows Settings in its own process. Returns false when the app should show it instead.
    func show(pane: String) -> Bool {
        guard SettingsProcessRoute.runsInOwnProcess(pane: pane, isEnabled: isEnabledNow()) else {
            return false
        }
        if let child, child.isRunning() {
            if link?.send(.show(pane: pane)) == true {
                requested?.pane = pane
                yieldActivation(to: child.processIdentifier)
                return true
            }
            // It no longer hears the app, as while it quits. Launching lets go of it, and it ends with its pipe.
            diagLog.warning("The settings process (pid \(child.processIdentifier)) no longer answers; starting another")
        }
        return launch(pane: pane)
    }

    /// Starts this app's own executable with the settings argument, its standard input and output piped.
    nonisolated static func launchExecutable(
        arguments: [String],
        onEnd: @escaping @Sendable (Int32) -> Void
    ) throws -> Child {
        guard let executable = Bundle.main.executableURL else { throw CocoaError(.fileNoSuchFile) }
        return try launch(executable, arguments: arguments, onEnd: onEnd)
    }

    /// Starts executable with its standard input and output piped. Tests start a harmless tool.
    nonisolated static func launch(
        _ executable: URL,
        arguments: [String],
        onEnd: @escaping @Sendable (Int32) -> Void
    ) throws -> Child {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let toChild = Pipe()
        let fromChild = Pipe()
        process.standardInput = toChild
        process.standardOutput = fromChild
        process.terminationHandler = { ended in onEnd(ended.terminationStatus) }
        try process.run()
        return Child(
            processIdentifier: process.processIdentifier,
            isRunning: { process.isRunning },
            fromChild: fromChild.fileHandleForReading,
            toChild: toChild.fileHandleForWriting
        )
    }

    private func launch(pane: String) -> Bool {
        // A process can stop running before its end is handled, so it is let go here instead.
        if child != nil {
            retire()
        }
        let launched = generation + 1
        let child: Child
        do {
            child = try launchChild([SettingsProcessRoute.launchArgument, pane]) { [weak self] status in
                Task { @MainActor [now = ContinuousClock.now] in self?.ended(generation: launched, status: status, at: now) }
            }
        } catch {
            diagLog.error("Couldn't start the settings process: \(error)")
            return false
        }
        generation = launched
        self.child = child
        requested = (pane, .now)
        link = SettingsLinkEndpoint(
            input: child.fromChild,
            output: child.toChild,
            onMessage: { [weak self] message in self?.receive(message) },
            onClose: { [weak self] in self?.linkClosed(generation: launched) }
        )
        watchUpdates()
        watchStatuses()
        yieldActivation(to: child.processIdentifier)
        diagLog.info("Started the settings process (pid \(child.processIdentifier)) on \(pane)")
        return true
    }

    /// Tells a settings process that handed a pane over that the app's window is up, once that
    /// window is key, so the process closes its own window only then.
    func appWindowOpened(_ window: NSWindow) {
        if let frame = handedOverFrame {
            handedOverFrame = nil
            window.setFrame(frame, display: false)
        }
        shownInAppWait?.cancel()
        shownInAppWait = nil
        guard link != nil else { return }
        let becameKey = NotificationCenter.default.notifications(named: NSWindow.didBecomeKeyNotification, object: window)
        guard !window.isKeyWindow else {
            link?.send(.shownInApp)
            return
        }
        shownInAppWait = Task { @MainActor [weak self] in
            for await _ in becameKey {
                self?.link?.send(.shownInApp)
                break
            }
            if !Task.isCancelled {
                self?.shownInAppWait = nil
            }
        }
    }

    /// The process closed its end, so nothing more is sent to it.
    private func linkClosed(generation closed: Int) {
        guard closed == generation else { return }
        link = nil
    }

    private func ended(generation ended: Int, status: Int32, at time: ContinuousClock.Instant) {
        guard ended == generation, child != nil else { return }
        diagLog.info("The settings process ended with status \(status)")
        let last = requested
        retire()
        if status != 0, let last, last.launchedAt.duration(to: time) < startupGrace, !SettingsProcessRoute.windowTargets.contains(last.pane) {
            diagLog.error("The settings process failed as it started; the app shows \(last.pane) instead")
            app.openInApp(last.pane)
        }
    }

    /// Lets go of the current settings process: its link, its watches, and what each page kept for it.
    private func retire() {
        child = nil
        requested = nil
        link?.close()
        link = nil
        updatesWatch?.cancel()
        updatesWatch = nil
        statusWatches.forEach { $0.cancel() }
        statusWatches = []
        shownInAppWait?.cancel()
        shownInAppWait = nil
        Self.processEnded(app)
    }

    /// Its last messages may not have arrived, so the settings and every store are read again,
    /// then each page undoes what only lasted while it ran. The link is gone, so nothing is sent.
    static func processEnded(_ app: AppSide) {
        app.reloadSettings()
        app.refreshPermissions()
        app.features.forEach { $0.reload() }
        for feature in app.features {
            feature.stores.sorted { $0.key < $1.key }.forEach { $0.value() }
        }
        app.features.forEach { $0.processEnded() }
    }

    private func receive(_ message: SettingsLinkMessage) {
        switch message {
        case .settingsChanged:
            link?.reloading {
                app.reloadSettings()
                app.features.forEach { $0.reload() }
            }
        case let .openInApp(pane, frame):
            handedOverFrame = frame
            requested = nil
            app.openInApp(pane)
        case let .pageChanged(pane):
            app.pageChanged(pane)
        case .checkForUpdates:
            app.checkForUpdates()
        case .quit:
            app.quit()
        case let .command(name, payload):
            run(name, payload)
        case let .storeChanged(store):
            link?.reloading { app.features.forEach { $0.stores[store]?() } }
        case let .request(id, name, payload):
            answer(id, name, payload)
        case .show, .updatesState, .shownInApp, .status, .reply:
            break
        }
    }

    /// Runs the page's request and sends back its answer, or the words of the error it threw.
    private func answer(_ id: UUID, _ name: String, _ payload: Data) {
        guard let handler = app.features.lazy.compactMap({ $0.requests[name] }).first else {
            diagLog.warning("The settings process asked \(name), which no page answers")
            link?.send(.reply(id: id, payload: nil, failure: "\(name)"))
            return
        }
        let asked = generation
        Task { @MainActor [weak self] in
            let reply: SettingsLinkMessage
            do {
                reply = try await .reply(id: id, payload: handler(payload), failure: nil)
            } catch {
                reply = .reply(id: id, payload: nil, failure: error.localizedDescription)
            }
            // A settings process started since would not know this request.
            guard let self, asked == generation else { return }
            link?.send(reply)
        }
    }

    private func run(_ command: String, _ payload: Data) {
        let handlers = app.features.compactMap { $0.commands[command] }
        if handlers.isEmpty {
            diagLog.warning("The settings process asked for \(command), which no page runs")
        }
        handlers.forEach { $0(payload) }
    }

    /// Sends a page's live state to the settings process, for state no observation reads.
    func send(status topic: String, payload: Data) {
        link?.send(.status(topic: topic, payload: payload))
    }

    /// Tells the settings process the app saved a store kept outside the defaults.
    func saved(store: String) {
        link?.send(.storeChanged(store: store))
    }

    /// Sends the updater state now and whenever it changes, for About and Privacy.
    private func watchUpdates() {
        let updatesState = app.updatesState
        updatesWatch = Task { @MainActor [weak self] in
            for await message in Observations({ updatesState() }) {
                self?.link?.send(message)
            }
        }
    }

    /// Sends each page's live state now and whenever it changes, leaving out a payload already sent.
    private func watchStatuses() {
        statusWatches = app.features.flatMap(\.statuses).map { topic, payload in watchStatus(topic, payload: payload) }
    }

    private func watchStatus(_ topic: String, payload: @escaping () -> Data?) -> Task<Void, Never> {
        Task { @MainActor [weak self] in
            var sent: Data?
            for await data in Observations({ payload() }) {
                guard let data, data != sent else { continue }
                sent = data
                self?.link?.send(.status(topic: topic, payload: data))
            }
        }
    }
}

extension SettingsProcessHost {
    static nonisolated func isEnabled(settingOn: Bool, isSettingsProcess: Bool, isTestHost: Bool) -> Bool {
        settingOn && !isSettingsProcess && !isTestHost
    }

    /// The system may hold back activation for a process the user didn't start.
    private func yieldActivation(to processIdentifier: pid_t) {
        if let app = NSRunningApplication(processIdentifier: processIdentifier) {
            NSApp.yieldActivation(to: app)
        }
    }

    /// What the app does for the settings process.
    struct AppSide {
        var reloadSettings: () -> Void
        var openInApp: (String) -> Void
        var pageChanged: (String) -> Void
        var checkForUpdates: () -> Void
        var quit: () -> Void
        /// The updater state to send, read inside an observation so changes are sent too.
        var updatesState: () -> SettingsLinkMessage
        /// Each page's live state, commands and reloads.
        var features: [SettingsAppFeature] = []
        /// Reads the grants again. Privacy can grant one in the settings process, which tells the app only for the welcome.
        var refreshPermissions: () -> Void = { /* Nothing to read without the app's permissions. */ }
    }
}
