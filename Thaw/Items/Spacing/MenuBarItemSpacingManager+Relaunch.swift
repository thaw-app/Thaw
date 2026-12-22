//
//  MenuBarItemSpacingManager+Relaunch.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension MenuBarItemSpacingManager {
    /// An error thrown when an app fails to terminate after force-quitting.
    private struct AppNotTerminatedError: Error {}

    /// Sleeps for the given duration without observing the caller's
    /// cancellation.
    ///
    /// A relaunch wave that has already told apps to quit must run to
    /// completion, because aborting it leaves those apps terminated and
    /// never relaunched. An unstructured task does not inherit the
    /// caller's cancellation, so the wait runs in full even when the
    /// surrounding task is cancelled; that also keeps a poll loop from
    /// spinning on the main actor when a cancelled sleep returns
    /// immediately.
    func sleepIgnoringCancellation(for duration: Duration) async {
        await Task {
            do {
                try await Task.sleep(for: duration)
            } catch {
                // The wave must finish, so cancellation is ignored here.
            }
        }.value
    }

    /// Asynchronously signals the given app to quit.
    private func signalAppToQuit(_ app: NSRunningApplication) async throws {
        if app.isTerminated {
            MenuBarItemSpacingManager.diagLog.debug(
                "Application \"\(app.logString)\" is already terminated"
            )
            return
        }

        MenuBarItemSpacingManager.diagLog.debug(
            "Signaling application \"\(app.logString)\" to quit"
        )

        if await !app.terminateAndWait(upTo: .seconds(forceTerminateDelay), sleep: sleepIgnoringCancellation) {
            MenuBarItemSpacingManager.diagLog.debug(
                """
                Application "\(app.logString)" did not terminate within \
                \(forceTerminateDelay) seconds, attempting to force terminate
                """
            )
            app.forceTerminate()
            await sleepIgnoringCancellation(for: .seconds(1))

            if !app.isTerminated {
                throw AppNotTerminatedError()
            }
        }

        MenuBarItemSpacingManager.diagLog.debug(
            "Application \"\(app.logString)\" terminated successfully"
        )
    }

    /// Asynchronously launches the app at the given URL.
    private func launchApp(
        at applicationURL: URL,
        bundleIdentifier: String
    ) async throws {
        if let app = NSWorkspace.shared.runningApplications.first(where: {
            $0.bundleIdentifier == bundleIdentifier
        }) {
            MenuBarItemSpacingManager.diagLog.debug(
                "Application \"\(app.logString)\" (\(bundleIdentifier)) is already open, so skipping launch"
            )
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        configuration.createsNewApplicationInstance = false
        configuration.promptsUserIfNeeded = false
        try await NSWorkspace.shared.openApplication(
            at: applicationURL,
            configuration: configuration
        )
        MenuBarItemSpacingManager.diagLog.debug(
            "Launched \(bundleIdentifier) via NSWorkspace.openApplication(at: \(applicationURL.path))"
        )
    }

    /// Asynchronously relaunches the given app.
    func relaunchApp(_ app: NSRunningApplication) async throws {
        struct RelaunchError: Error {}
        guard
            let url = app.bundleURL,
            let bundleIdentifier = app.bundleIdentifier
        else {
            throw RelaunchError()
        }
        try await signalAppToQuit(app)
        if app.isTerminated {
            try await launchApp(at: url, bundleIdentifier: bundleIdentifier)
        } else {
            throw RelaunchError()
        }
    }
}

private extension NSRunningApplication {
    var logString: String {
        localizedName ?? bundleIdentifier ?? "<NIL>"
    }
}
