//
//  ProfileSwitchAnnouncer.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import ThawModuleKit

/// Tells modules that Thaw is switching profiles, so the Scripts module can run
/// the user's scripts. Thaw doesn't wait for any module to answer.
enum ProfileSwitchAnnouncer {
    private static var backlog = ProfileSwitchBacklog()
    /// Whether ModuleHost has the Scripts module running.
    private(set) static var isScriptsRunning = false
    /// Set once per process.
    private static var listeningObserver: NSObjectProtocol?

    /// Posts one phase to the modules. Under unit tests it posts nothing, so a running Scripts
    /// module can't run the user's scripts; tests replace it to see what would be sent.
    static var deliver: (Notification.Name, [String: String]) -> Void = { name, userInfo in
        guard !TestHosting.isActive(environment: ProcessInfo.processInfo.environment) else { return }
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: userInfo, deliverImmediately: true)
    }

    /// The notification for one phase of a switch, or nil without a bundle ID to scope it to.
    static func notification(
        _ phase: ProfileSwitch.Phase,
        _ event: ProfileSwitch,
        hostBundleIdentifier: String?
    ) -> (name: Notification.Name, userInfo: [String: String])? {
        guard let hostBundleIdentifier else { return nil }
        return (ProfileSwitch.notificationName(phase, hostBundleIdentifier: hostBundleIdentifier), event.userInfo)
    }

    /// Waits for the Scripts module to say it listens, and sends it the switch held until then.
    /// Call before modules start, so the first answer isn't missed.
    static func startListeningForScripts() {
        guard listeningObserver == nil, let host = Bundle.main.bundleIdentifier else { return }
        listeningObserver = DistributedNotificationCenter.default().addObserver(
            forName: ProfileSwitch.listeningNotificationName(hostBundleIdentifier: host),
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated { scriptsListening() }
        }
    }

    /// The Scripts module listens now: sends the switch held until then. Any process can post this
    /// notification, so it counts only while the module runs.
    static func scriptsListening(at now: ContinuousClock.Instant = .now) {
        guard isScriptsRunning else { return }
        for (phase, event) in backlog.moduleListening(at: now) {
            send(phase, event)
        }
    }

    /// A module runs now. Asks the Scripts module whether it listens, since an answer before this didn't count.
    static func moduleStarted(bundleIdentifier: String) {
        guard let host = Bundle.main.bundleIdentifier, bundleIdentifier == SavedScripts.domain(hostBundleIdentifier: host)
        else {
            return
        }
        isScriptsRunning = true
        deliver(ProfileSwitch.listeningQueryNotificationName(hostBundleIdentifier: host), [:])
    }

    /// A module quit. Switches made while the Scripts module is gone wait for it to listen again.
    static func moduleQuit(bundleIdentifier: String) {
        guard let host = Bundle.main.bundleIdentifier, bundleIdentifier == SavedScripts.domain(hostBundleIdentifier: host)
        else {
            return
        }
        isScriptsRunning = false
        backlog.moduleStopped()
    }

    /// Announces one phase of a switch, or holds it while the Scripts module isn't listening.
    static func post(_ phase: ProfileSwitch.Phase, _ event: ProfileSwitch) {
        if backlog.shouldSend(phase, event, at: .now) {
            send(phase, event)
        }
    }

    /// Posts the phase's notification under Thaw's bundle ID.
    private static func send(_ phase: ProfileSwitch.Phase, _ event: ProfileSwitch) {
        guard let notification = notification(phase, event, hostBundleIdentifier: Bundle.main.bundleIdentifier) else { return }
        deliver(notification.name, notification.userInfo)
    }
}
