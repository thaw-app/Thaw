//
//  LiveBench.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Darwin

/// What the live benchmarks share: a run that starts once the app has launched, prints each line for the
/// script that launched it, and quits the normal way, with a failing status when the run found problems.
enum LiveBench {
    private struct Run {
        let verdict: ([String]) -> String
        let body: (AppState) async -> [String]
    }

    /// Long enough for a login with many status items; without Accessibility the scan never starts.
    private static let scanTimeout: Duration = .seconds(120)

    private static var launchObserver: (any NSObjectProtocol)?
    private static var pending: Run?

    /// Waits for the app to finish launching when the launch argument asks for a run. Called once,
    /// before the app's main; the delegate launches AppState as the app finishes launching.
    static func startAfterLaunch(
        ifRequested argument: String,
        verdict: @escaping ([String]) -> String,
        run body: @escaping (AppState) async -> [String]
    ) {
        guard ProcessInfo.processInfo.arguments.contains(argument) else { return }
        pending = Run(verdict: verdict, body: body)
        launchObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didFinishLaunchingNotification,
            object: nil,
            queue: .main
        ) { _ in
            MainActor.assumeIsolated { start() }
        }
    }

    private static func start() {
        if let launchObserver {
            NotificationCenter.default.removeObserver(launchObserver)
        }
        launchObserver = nil
        guard let run = pending else { return }
        pending = nil
        // A task, so the run starts after the delegate's own launch work, whichever observer ran first.
        Task {
            let problems: [String]
            if let appState = LiveApp.appState {
                problems = await run.body(appState)
            } else {
                problems = ["the app did not start"]
                emit(run.verdict(problems))
            }
            if !problems.isEmpty {
                // AppKit ends a quit with exit(0), so a failed run swaps in its status after the quit work is done.
                atexit { _exit(1) }
            }
            // The normal quit, so Thaw's own quit work runs as it does for any quit.
            NSApp.terminate(nil)
        }
    }

    /// Flushed per line: the script reads the output from a file, and a quit would lose a buffered tail.
    static func emit(_ line: String) {
        print(line)
        fflush(stdout)
    }

    static func scanSettled(_ appState: AppState) async -> Bool {
        let deadline = ContinuousClock.now.advanced(by: scanTimeout)
        // Bootstrap makes the first scan when it reaches the item manager, and notes the launch settle with it.
        while appState.itemManager.initialCacheTask == nil {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(250))
        }
        await appState.itemManager.initialCacheTask?.value
        // Ends by the settle's own deadline even when the bar never steadies.
        await appState.barSettling.settled()
        return appState.itemInventory.itemCache.displayID != nil
    }
}

extension ResidentBench.Surface {
    static func thawBar(_ menuBarManager: MenuBarManager) -> Self {
        Self(
            name: "the Thaw Bar",
            show: {
                guard let screen = NSScreen.activeMenuBarScreenOrMain else { return }
                menuBarManager.thawBarPanel.show(section: .hidden, on: screen)
            },
            isShown: { menuBarManager.thawBarPanelIfCreated?.isVisible == true },
            // close(), not hide(): hide() would also hide the section on the live bar.
            close: { menuBarManager.thawBarPanelIfCreated?.close() }
        )
    }

    static func search(_ menuBarManager: MenuBarManager) -> Self {
        Self(
            name: "search",
            show: { menuBarManager.searchPanel.show() },
            isShown: { menuBarManager.searchPanelIfCreated?.isVisible == true },
            close: { menuBarManager.searchPanelIfCreated?.close() }
        )
    }

    static func iconPane(_ menuBarManager: MenuBarManager) -> Self {
        let controlItem = menuBarManager.section(withName: .visible)?.controlItem
        return Self(
            name: "the icon pane",
            show: { controlItem.map { $0.iconPane?.toggle(itemFrame: $0.onScreenFrame) } },
            isShown: { controlItem?.iconPane?.isOpen == true },
            close: { controlItem?.iconPane?.close() }
        )
    }
}
