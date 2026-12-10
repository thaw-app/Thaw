//
//  PunktoSingleInstance.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Keeps a second copy of Punkto, such as a debug build, from hiding apps next to the first, with
/// Thaw's rule and guard. The copy that starts asks which one to keep.
enum PunktoSingleInstance {
    /// The release bundle identifier. Other builds append one component, such as `.debug`.
    nonisolated static let baseBundleIdentifier = "org.thaw.punkto"

    /// What the panel and About are launched with. They run as processes of the same app, and are
    /// not copies of it.
    nonisolated static let sideProcessArguments = [PunktoPanelProcess.argument, PunktoAbout.argument]

    /// Shared by every Punkto build, so a release and a debug copy exclude each other.
    private static let lock = InstanceLock(url: InstanceLock.url(forAppNamed: "Punkto"))

    nonisolated static func isCopy(bundleIdentifier: String?, ownBundleIdentifier: String?) -> Bool {
        SingleInstanceRule.isCopy(bundleIdentifier: bundleIdentifier, of: baseBundleIdentifier, ownBundleIdentifier: ownBundleIdentifier)
    }

    /// The running apps without any Punkto copy's panel or About. An About window outlives the panel
    /// that started it, so its parent doesn't mark it as a copy's own process.
    nonisolated static func appLaunches(
        among running: [SingleInstanceRule.RunningProcess],
        ownBundleIdentifier: String?,
        arguments: (pid_t) -> [String]?
    ) -> [SingleInstanceRule.RunningProcess] {
        running.filter { process in
            guard isCopy(bundleIdentifier: process.bundleIdentifier, ownBundleIdentifier: ownBundleIdentifier) else { return true }
            return !(arguments(process.processIdentifier) ?? []).contains(where: sideProcessArguments.contains)
        }
    }

    /// Takes the instance lock and checks the running apps, asking before launch goes on when another
    /// copy is found. Returns false when this copy is quitting.
    @discardableResult
    static func enforce() -> Bool {
        let own = Bundle.main.bundleIdentifier
        let decision = SingleInstanceRule.decide(
            ownProcessIdentifier: ProcessInfo.processInfo.processIdentifier,
            isAppLaunch: true,
            lock: lock.tryAcquire(),
            relaunchedFrom: nil,
            running: appLaunches(among: SingleInstanceGuard.runningProcesses(), ownBundleIdentifier: own, arguments: ProcessTable.arguments),
            isCopy: { isCopy(bundleIdentifier: $0, ownBundleIdentifier: own) }
        )
        return SingleInstanceGuard.resolve(decision, actions: .live(lock: lock, ask: askWhichCopyToKeep, reportFailure: showFailure))
    }

    private static func askWhichCopyToKeep(_ others: [SingleInstanceRule.RunningProcess]) -> SingleInstanceGuard.Choice {
        let text = PunktoSingleInstancePrompt(SingleInstanceRule.Wording(others), appName: Bundle.main.displayName)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = text.title
        alert.informativeText = text.message
        alert.addButton(withTitle: String(localized: "Quit This Copy", bundle: .module))
        alert.addButton(withTitle: text.continueButton)
        NSApp.activate()
        return alert.runModal() == .alertSecondButtonReturn ? .quitOtherCopies : .quitThisCopy
    }

    private static func showFailure(_ others: [SingleInstanceRule.RunningProcess]) {
        let text = PunktoSingleInstancePrompt(SingleInstanceRule.Wording(others), appName: Bundle.main.displayName)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = text.failureTitle
        alert.informativeText = text.failureMessage
        alert.runModal()
    }
}

/// The words of the prompt and of the alert shown when the other copy won't quit, as Thaw words its own.
nonisolated struct PunktoSingleInstancePrompt: Equatable {
    var title: String
    var message: String
    var continueButton: String
    var failureTitle: String
    var failureMessage: String

    init(_ wording: SingleInstanceRule.Wording, appName: String) {
        let onlyOne = String(localized: "Only one copy of \(appName) can manage the menu bar at a time.", bundle: .module)
        switch wording {
        case .unnamed:
            title = String(localized: "Another Copy of \(appName) Is Running", bundle: .module)
            message = onlyOne + " "
                + String(localized: "Quit this copy, or quit the other copy and continue opening this one.", bundle: .module)
            continueButton = String(localized: "Quit It and Continue", bundle: .module)
            failureTitle = String(localized: "Couldn't Quit the Other Copy", bundle: .module)
            failureMessage = String(
                localized: "The other copy of \(appName) is still running, so this copy will quit instead.",
                bundle: .module
            )
        case let .one(name):
            title = String(localized: "\(name) Is Already Running", bundle: .module)
            message = onlyOne + " "
                + String(localized: "Quit this copy, or quit \(name) and continue opening this one.", bundle: .module)
            continueButton = String(localized: "Quit \(name) and Continue", bundle: .module)
            failureTitle = String(localized: "Couldn't Quit \(name)", bundle: .module)
            failureMessage = String(localized: "\(name) didn't quit, so this copy of \(appName) will quit instead.", bundle: .module)
        case let .several(names):
            let list = names.formatted(.list(type: .and))
            title = String(localized: "Other Copies of \(appName) Are Running", bundle: .module)
            message = String(localized: "\(list) are running.", bundle: .module) + " " + onlyOne + " "
                + String(localized: "Quit this copy, or quit them and continue opening this one.", bundle: .module)
            continueButton = String(localized: "Quit Them and Continue", bundle: .module)
            failureTitle = String(localized: "Couldn't Quit the Other Copies", bundle: .module)
            failureMessage = String(localized: "\(list) didn't quit, so this copy of \(appName) will quit instead.", bundle: .module)
        }
    }
}
