//
//  SettingsProcessHostTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Observation
import Testing
@testable import Thaw

/// Waits on the main actor until the condition holds, or gives up after the timeout.
/// It returns as soon as the condition holds, so the generous limit only matters
/// on a busy runner, where pipe messages can take seconds.
@MainActor
func settingsLinkWait(timeout: Duration = .seconds(15), until condition: () -> Bool) async -> Bool {
    let clock = ContinuousClock()
    let tick = Duration.milliseconds(10)
    var waited = Duration.zero
    while !condition() {
        guard waited < timeout else { return false }
        let slept = await clock.measure { try? await Task.sleep(for: tick) }
        // Time another test holds the main actor doesn't count, since the delivery waits behind it too.
        waited += min(slept, tick * 5)
    }
    return true
}

/// The settings process as the host sees it, played by pipes in this process.
@MainActor
private final class FakeSettingsChild {
    struct Launched {
        let arguments: [String]
        let onEnd: @Sendable (Int32) -> Void
        let toChild: Pipe
        let fromChild: Pipe
        let end: SettingsLinkEndpoint
    }

    var isRunning = true
    var failsToLaunch = false
    private(set) var launches = [Launched]()
    private(set) var received = [SettingsLinkMessage]()

    /// What reached the child, leaving out the notices any defaults write in the test process sends.
    var receivedMessages: [SettingsLinkMessage] {
        received.filter { $0 != .settingsChanged }
    }

    func launch(arguments: [String], onEnd: @escaping @Sendable (Int32) -> Void) throws -> SettingsProcessHost.Child {
        if failsToLaunch {
            throw CocoaError(.fileNoSuchFile)
        }
        let toChild = Pipe()
        let fromChild = Pipe()
        let end = SettingsLinkEndpoint(
            input: toChild.fileHandleForReading,
            output: fromChild.fileHandleForWriting,
            onMessage: { [weak self] in self?.received.append($0) }
        )
        launches.append(Launched(arguments: arguments, onEnd: onEnd, toChild: toChild, fromChild: fromChild, end: end))
        return SettingsProcessHost.Child(
            processIdentifier: -1,
            isRunning: { [weak self] in self?.isRunning ?? false },
            fromChild: fromChild.fileHandleForReading,
            toChild: toChild.fileHandleForWriting
        )
    }
}

/// A page's live state, which the host watches and sends.
@MainActor
@Observable
private final class StatusSource {
    var value = 0
}

/// What the host asked the app to do.
@MainActor
private final class AppSideCalls {
    var reloads = 0
    var openedInApp = [String]()
    var pagesChanged = [String]()
    var updateChecks = 0
    var quits = 0
    var processEnds = 0
    var storeReloads = 0
    /// Each read and the page's end, in the order the host ran them.
    var steps = [String]()
    /// A topic the host keeps sending, so a test can count the watches left running.
    let status = StatusSource()

    func side() -> SettingsProcessHost.AppSide {
        SettingsProcessHost.AppSide(
            reloadSettings: {
                self.reloads += 1
                self.steps.append("settings")
            },
            openInApp: { self.openedInApp.append($0) },
            pageChanged: { self.pagesChanged.append($0) },
            checkForUpdates: { self.updateChecks += 1 },
            quit: { self.quits += 1 },
            updatesState: { .updatesState(canCheck: true, lastCheck: nil) },
            features: [SettingsAppFeature(
                statuses: ["test.status": { SettingsLinkPayload.encode(self.status.value) }],
                reload: { self.steps.append("page") },
                stores: ["test.store": {
                    self.storeReloads += 1
                    self.steps.append("store")
                }],
                processEnded: {
                    self.processEnds += 1
                    self.steps.append("ended")
                }
            )],
            refreshPermissions: { self.steps.append("permissions") }
        )
    }
}

@Suite("Settings process host")
@MainActor
struct SettingsProcessHostTests {
    private let child = FakeSettingsChild()
    private let calls = AppSideCalls()

    private func host(isEnabled: Bool = true, startupGrace: Duration = .seconds(60)) -> SettingsProcessHost {
        let child = child
        return SettingsProcessHost(
            app: calls.side(),
            isEnabled: { isEnabled },
            startupGrace: startupGrace,
            launch: { try child.launch(arguments: $0, onEnd: $1) }
        )
    }

    @Test("Settings runs in its own process unless the setting is turned off")
    func onByDefault() {
        #expect(Defaults.DefaultValue.settingsInOwnProcess)
    }

    @Test("Nothing starts while the setting is off, or for a pane that needs the app", .scratchDefaults)
    func declinedOpens() {
        Defaults.set(false, forKey: .layoutInSettingsProcess)
        #expect(!host(isEnabled: false).show(pane: "General"))
        let host = host()
        #expect(!host.show(pane: "Menu Bar Layout"))
        #expect(child.launches.isEmpty)
    }

    @Test("The first open starts the process on the pane and sends it the updater state")
    func launchSendsUpdatesState() async {
        let host = host()
        #expect(host.show(pane: "About"))
        #expect(child.launches.map(\.arguments) == [["--settings", "About"]])
        #expect(await settingsLinkWait { child.receivedMessages.contains(.updatesState(canCheck: true, lastCheck: nil)) })
    }

    @Test("An open while the process runs brings it to the pane instead of starting another")
    func runningProcessIsReused() async {
        let host = host()
        #expect(host.show(pane: "General"))
        #expect(host.show(pane: "Privacy"))
        #expect(child.launches.count == 1)
        #expect(await settingsLinkWait { child.receivedMessages.contains(.show(pane: "Privacy")) })
    }

    @Test("Each message from the process reaches the app")
    func messagesReachTheApp() async throws {
        let host = host()
        #expect(host.show(pane: "General"))
        let end = try #require(child.launches.first?.end)
        for message: SettingsLinkMessage in [
            .openInApp(pane: "Menu Bar Layout"), .pageChanged(pane: "About"), .checkForUpdates, .quit,
            .show(pane: "General"), .updatesState(canCheck: false, lastCheck: nil), .settingsChanged,
        ] {
            end.send(message)
        }
        #expect(await settingsLinkWait { calls.quits == 1 && calls.reloads > 0 })
        #expect(calls.openedInApp == ["Menu Bar Layout"])
        #expect(calls.pagesChanged == ["About"])
        #expect(calls.updateChecks == 1)
    }

    @Test("A process that ended is started again on the next open")
    func endedProcessIsRestarted() async throws {
        let host = host()
        #expect(host.show(pane: "General"))
        try #require(child.launches.first).onEnd(0)
        await mainActorQueueDrained()
        #expect(host.show(pane: "About"))
        #expect(child.launches.count == 2)
    }

    @Test("The end of an earlier process leaves the one started after it alone")
    func staleEndIsIgnored() async throws {
        let host = host()
        #expect(host.show(pane: "General"))
        child.isRunning = false
        #expect(host.show(pane: "About"))
        child.isRunning = true
        try #require(child.launches.first).onEnd(0)
        await mainActorQueueDrained()
        #expect(host.show(pane: "Privacy"))
        #expect(child.launches.count == 2)
    }

    @Test("A process that stopped before its end was handled is let go once when the next one starts")
    func stoppedProcessIsRetiredOnce() async throws {
        let host = host()
        #expect(host.show(pane: "General"))
        child.isRunning = false
        #expect(host.show(pane: "About"))
        #expect(calls.processEnds == 1, "the pages let go of the first process")
        child.isRunning = true
        try #require(child.launches.first).onEnd(0)
        await mainActorQueueDrained()
        #expect(calls.processEnds == 1, "its late end changes nothing")

        let changed = try SettingsLinkMessage.status(topic: "test.status", payload: #require(SettingsLinkPayload.encode(7)))
        calls.status.value = 7
        #expect(await settingsLinkWait { child.receivedMessages.contains(changed) })
        await mainActorQueueDrained()
        #expect(child.receivedMessages.count { $0 == changed } == 1, "only the new process's watch sends the change")
    }

    @Test("A process that ends reads the settings and stores again, since its last notice may not have arrived")
    func endReadsEverythingAgain() async throws {
        let host = host()
        #expect(host.show(pane: "General"))
        let launched = try #require(child.launches.first)
        // The process closed its end before its notice went out, so the notice never reaches the app.
        try launched.fromChild.fileHandleForWriting.close()
        #expect(await settingsLinkWait { !host.isLinked })
        calls.steps = []
        launched.onEnd(0)
        #expect(await settingsLinkWait { calls.processEnds == 1 })
        #expect(calls.steps == ["settings", "permissions", "page", "store", "ended"])
        await mainActorQueueDrained()
        #expect(calls.steps.count == 5, "the reads send nothing that comes back")
    }

    @Test("The late end of an earlier process reads nothing again")
    func staleEndReadsNothing() async throws {
        let host = host()
        #expect(host.show(pane: "General"))
        child.isRunning = false
        #expect(host.show(pane: "About"))
        #expect(calls.storeReloads == 1, "letting go of the stopped process read the stores")
        child.isRunning = true
        try #require(child.launches.first).onEnd(0)
        await mainActorQueueDrained()
        #expect(calls.storeReloads == 1)
        #expect(calls.processEnds == 1)
    }

    @Test("A process that fails to start leaves the app to show Settings, and the next open tries again")
    func failedLaunch() {
        let host = host()
        child.failsToLaunch = true
        #expect(!host.show(pane: "General"))
        child.failsToLaunch = false
        #expect(host.show(pane: "General"))
        #expect(child.launches.count == 1)
    }

    @Test("The app's window tells the process it's up only once it becomes key")
    func appWindowWaitsForKey() async throws {
        let host = host()
        let window = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: true)
        host.appWindowOpened(window)
        #expect(host.show(pane: "General"))
        host.appWindowOpened(window)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!child.receivedMessages.contains(.shownInApp), "Nothing is sent before the window is key")
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: window)
        #expect(await settingsLinkWait { child.receivedMessages.contains(.shownInApp) })
        #expect(child.receivedMessages.count { $0 == .shownInApp } == 1)
    }

    @Test("The app's window opens where the process's window was, for that hand-over only")
    func appWindowTakesTheHandedOverFrame() async throws {
        let host = host()
        #expect(host.show(pane: "General"))
        let end = try #require(child.launches.first?.end)
        let frame = CGRect(x: 120, y: 80, width: 1018, height: 720)
        end.send(.openInApp(pane: "Menu Bar Layout", frame: frame))
        #expect(await settingsLinkWait { calls.openedInApp == ["Menu Bar Layout"] })
        let window = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: true)
        host.appWindowOpened(window)
        #expect(window.frame == frame)
        let later = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: true)
        host.appWindowOpened(later)
        #expect(later.frame == .zero, "A window opened later keeps its own place")
    }

    @Test("A later app window replaces the wait for an earlier one")
    func laterAppWindowReplacesWait() async throws {
        let host = host()
        let first = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: true)
        let second = NSWindow(contentRect: .zero, styleMask: [], backing: .buffered, defer: true)
        #expect(host.show(pane: "General"))
        host.appWindowOpened(first)
        host.appWindowOpened(second)
        try await Task.sleep(for: .milliseconds(50))
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: first)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!child.receivedMessages.contains(.shownInApp), "The earlier window no longer counts")
        NotificationCenter.default.post(name: NSWindow.didBecomeKeyNotification, object: second)
        #expect(await settingsLinkWait { child.receivedMessages.contains(.shownInApp) })
        #expect(child.receivedMessages.count { $0 == .shownInApp } == 1)
    }

    @Test("A process that closed its end is replaced on the next open, which would not reach it")
    func closedEndIsReplaced() async throws {
        let host = host()
        #expect(host.show(pane: "General"))
        let launched = try #require(child.launches.first)
        try launched.fromChild.fileHandleForWriting.close()
        #expect(await settingsLinkWait { !host.isLinked })
        #expect(host.show(pane: "Privacy"))
        #expect(child.launches.map(\.arguments).last == ["--settings", "Privacy"])
        #expect(child.launches.count == 2 && host.isLinked)
        try await Task.sleep(for: .milliseconds(100))
        #expect(!child.receivedMessages.contains(.show(pane: "Privacy")))
    }

    @Test("The app shows the page asked for last when the process fails as it starts, and only then", arguments: [
        (1, .seconds(60), ["Privacy"]),
        (0, .seconds(60), []),
        (1, .zero, []),
    ] as [(Int32, Duration, [String])])
    func failedStart(status: Int32, startupGrace: Duration, shownInApp: [String]) async throws {
        let host = host(startupGrace: startupGrace)
        #expect(host.show(pane: "General"))
        #expect(host.show(pane: "Privacy"))
        let launched = try #require(child.launches.first)
        launched.end.send(.pageChanged(pane: "General"))
        #expect(await settingsLinkWait { calls.pagesChanged == ["General"] })
        launched.onEnd(status)
        #expect(await settingsLinkWait { calls.processEnds == 1 })
        #expect(calls.openedInApp == shownInApp)
    }

    @Test("A start that failed in time is recovered even when the app hears of it late")
    func lateNews() async throws {
        let host = host(startupGrace: .seconds(1))
        #expect(host.show(pane: "General"))
        try #require(child.launches.first).onEnd(1)
        // Holds the main actor past the grace.
        usleep(1_200_000)
        #expect(await settingsLinkWait { calls.processEnds == 1 })
        #expect(calls.openedInApp == ["General"])
    }

    @Test("A process that fails after handing its page to the app doesn't bring another page up")
    func failureAfterHandOver() async throws {
        let host = host()
        #expect(host.show(pane: "General"))
        let launched = try #require(child.launches.first)
        launched.end.send(.openInApp(pane: "Menu Bar Layout"))
        #expect(await settingsLinkWait { calls.openedInApp == ["Menu Bar Layout"] })
        launched.onEnd(1)
        #expect(await settingsLinkWait { calls.processEnds == 1 })
        #expect(calls.openedInApp == ["Menu Bar Layout"])
    }
}
