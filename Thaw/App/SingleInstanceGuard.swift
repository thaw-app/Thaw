//
//  SingleInstanceGuard.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

nonisolated extension InstanceLock {
    /// Shared by every Thaw build, so a release and a debug copy exclude each other.
    static var defaultURL: URL {
        url(forAppNamed: "Thaw")
    }
}

/// Thaw's side of the single-instance guard: a normal launch takes the instance lock, and when another
/// copy holds it or runs, the person chooses which one to keep.
extension SingleInstanceGuard {
    fileprivate static let lock = InstanceLock(url: InstanceLock.defaultURL)

    /// True once this process holds the instance lock, which it keeps until it exits.
    static var holdsInstanceLock: Bool {
        lock.isHeld
    }

    /// Takes the instance lock and checks the running apps, asking before launch goes on when another
    /// copy is found. Returns false when this copy is quitting.
    @discardableResult
    static func enforce() -> Bool {
        let info = ProcessInfo.processInfo
        let launchMode = SingleInstanceRule.launchMode(arguments: info.arguments, environment: info.environment)
        guard launchMode == .app else { return true }
        let relaunchedFrom = SingleInstanceRule.relaunchedFrom(arguments: info.arguments)
        // The copy a restart replaces holds the lock until it exits.
        let lockState = waitForLock(polls: relaunchedFrom == nil ? 0 : relaunchPolls, pause: pause, attempt: lock.tryAcquire)
        let decision = SingleInstanceRule.decide(
            ownProcessIdentifier: info.processIdentifier,
            ownBundleIdentifier: Bundle.main.bundleIdentifier,
            launchMode: launchMode,
            lock: lockState,
            relaunchedFrom: relaunchedFrom,
            running: runningProcesses()
        )
        return resolve(decision, actions: .live)
    }
}

extension SingleInstanceGuard.Actions {
    static var live: Self {
        .live(lock: SingleInstanceGuard.lock, ask: askWhichCopyToKeep, reportFailure: showFailure)
    }

    private static func askWhichCopyToKeep(_ others: [SingleInstanceRule.RunningProcess]) -> SingleInstanceGuard.Choice {
        let text = SingleInstancePrompt(SingleInstanceRule.Wording(others), appName: Constants.displayName)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = text.title
        alert.informativeText = text.message
        alert.addButton(withTitle: String(localized: "Quit This Copy"))
        alert.addButton(withTitle: text.continueButton)
        NSApp.activate()
        return alert.runModal() == .alertSecondButtonReturn ? .quitOtherCopies : .quitThisCopy
    }

    private static func showFailure(_ others: [SingleInstanceRule.RunningProcess]) {
        let text = SingleInstancePrompt(SingleInstanceRule.Wording(others), appName: Constants.displayName)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = text.failureTitle
        alert.informativeText = text.failureMessage
        alert.runModal()
    }
}

/// The words of the prompt and of the alert shown when the other copy won't quit.
nonisolated struct SingleInstancePrompt: Equatable {
    var title: String
    var message: String
    var continueButton: String
    var failureTitle: String
    var failureMessage: String

    init(_ wording: SingleInstanceRule.Wording, appName: String) {
        let onlyOne = String(localized: "Only one copy of \(appName) can manage the menu bar at a time.")
        switch wording {
        case .unnamed:
            title = String(localized: "Another Copy of \(appName) Is Running")
            message = onlyOne + " " + String(localized: "Quit this copy, or quit the other copy and continue opening this one.")
            continueButton = String(localized: "Quit It and Continue")
            failureTitle = String(localized: "Couldn’t Quit the Other Copy")
            failureMessage = String(localized: "The other copy of \(appName) is still running, so this copy will quit instead.")
        case let .one(name):
            title = String(localized: "\(name) Is Already Running")
            message = onlyOne + " " + String(localized: "Quit this copy, or quit \(name) and continue opening this one.")
            continueButton = String(localized: "Quit \(name) and Continue")
            failureTitle = String(localized: "Couldn’t Quit \(name)")
            failureMessage = String(localized: "\(name) didn’t quit, so this copy of \(appName) will quit instead.")
        case let .several(names):
            let list = names.formatted(.list(type: .and))
            title = String(localized: "Other Copies of \(appName) Are Running")
            message = String(localized: "\(list) are running.") + " " + onlyOne + " "
                + String(localized: "Quit this copy, or quit them and continue opening this one.")
            continueButton = String(localized: "Quit Them and Continue")
            failureTitle = String(localized: "Couldn’t Quit the Other Copies")
            failureMessage = String(localized: "\(list) didn’t quit, so this copy of \(appName) will quit instead.")
        }
    }
}
