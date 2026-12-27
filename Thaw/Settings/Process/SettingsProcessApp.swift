//
//  SettingsProcessApp.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// `Thaw --settings <pane>`: Settings in a process the app started, with AppState built but never
/// launched. It ends when its last window closes, What's New and Acknowledgements included.
struct SettingsProcessApp: App {
    @NSApplicationDelegateAdaptor private var delegate: SettingsProcessDelegate

    static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains(SettingsProcessRoute.launchArgument)
    }

    var body: some Scene {
        WindowActionBridge(registerWindowActions: delegate.appState.registerWindowActions)
        SettingsWindow(appState: delegate.appState)
        WhatsNewWindow(appState: delegate.appState)
        PermissionsWindow(appState: delegate.appState)
        AcknowledgementsWindow(appState: delegate.appState)
    }
}

extension SettingsProcessApp {
    /// What this process sets up on its own AppState, which never launches: the stored settings, and notifications,
    /// which Privacy asks for from here. macOS keys the grant by bundle, so it covers the app too.
    @MainActor
    static func prepare(_ appState: AppState) {
        appState.settings.loadStoredValues()
        // The update check goes to the app: this process's updater forwards it.
        appState.userNotificationManager.performSetup(checkForUpdates: { [weak appState] in appState?.updatesManager.checkForUpdates() })
    }
}

@MainActor
private final class SettingsProcessDelegate: NSObject, NSApplicationDelegate {
    let appState = AppState()
    private lazy var session = SettingsProcessSession(
        navigationState: appState.navigationState,
        side: SettingsProcessSession.ProcessSide(
            reloadSettings: { [appState] in appState.settings.loadStoredValues() },
            showSettings: { [appState] in
                NSApp.activate()
                appState.openWindow(.settings)
            },
            updatesStateChanged: { [appState] canCheck, lastCheck in
                appState.updatesManager.canCheckForUpdates = canCheck
                appState.updatesManager.lastUpdateCheckDate = lastCheck
            },
            terminate: { NSApp.terminate(nil) },
            showWindow: { [appState] target in
                NSApp.activate()
                appState.openSettingsProcessWindow(target)
            },
            // The hand-over starts from a click in Settings, so its window is the main one.
            settingsFrame: { NSApp.mainWindow?.frame },
            isSettingsShown: { [appState] in appState.navigationState.isSettingsPresented },
            features: SettingsLinkFeatures.child(appState)
        )
    )
    private let appPID = getppid()
    private var windowWatch: Task<Void, Never>?

    override init() {
        super.init()
        SettingsProcessApp.prepare(appState)
        session.selectLaunchPane(in: ProcessInfo.processInfo.arguments)
        SettingsRemote.current = SettingsRemote { [weak self] in self?.session.send($0) }
        appState.updatesManager.forwardCheck = { [weak self] in
            // The updater's windows belong to the app, which may only come forward if this process lets it.
            if let app = self.flatMap({ NSRunningApplication(processIdentifier: $0.appPID) }) {
                NSApp.yieldActivation(to: app)
            }
            self?.session.send(.checkForUpdates)
        }
    }

    func applicationDidFinishLaunching(_: Notification) {
        NSApp.setActivationPolicy(.regular)
        ProcessDisplayName.set(String(localized: "\(Constants.displayName) Settings"))
        NSApp.activate()
        // The app writes to standard input. When it closes, the app has gone, and so does this process.
        session.start(input: .standardInput, output: .standardOutput, onClose: { exit(0) })
        endAfterLastWindow()
        if let target = SettingsProcessRoute.launchPane(in: ProcessInfo.processInfo.arguments),
           SettingsProcessRoute.windowTargets.contains(target)
        {
            appState.openSettingsProcessWindow(target)
        } else {
            appState.openWindow(.settings)
        }
    }

    private func endAfterLastWindow() {
        let watch = SettingsProcessWindowWatch(
            isWindowOpen: { [appState] in appState.hasOpenWindow },
            isWindowWaiting: { SettingsProcessWindowWatch.isWaiting(in: NSApp) }
        )
        windowWatch = Task {
            await watch.untilLastWindowCloses()
            guard !Task.isCancelled else { return }
            NSApp.terminate(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool {
        true
    }

    func applicationShouldTerminate(_: NSApplication) -> NSApplication.TerminateReply {
        session.willTerminate(hasOpenWindow: NSApp.windows.contains { $0.isVisible && $0.canBecomeMain })
        return .terminateNow
    }
}
