//
//  SettingsProcessWindowWatch.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Observation

/// Tells when the settings process has no window left. AppKit asks to terminate after the last window closes,
/// but not every time, and the process then stays with its memory until the app quits.
@MainActor
struct SettingsProcessWindowWatch {
    /// Whether one of Thaw's windows is open. Observed, so it has to read observable state.
    var isWindowOpen: @MainActor @Sendable () -> Bool
    /// Whether a window is minimized, hidden with the app, or open without being one of Thaw's.
    var isWindowWaiting: () -> Bool
    /// Leaves time for one window to follow another, as Settings does after the welcome.
    var pause: Duration = .seconds(1)

    /// Returns once a window has been open and none is left, or when cancelled.
    func untilLastWindowCloses() async {
        var hasOpened = false
        for await isOpen in Observations(isWindowOpen) {
            hasOpened = hasOpened || isOpen
            while hasOpened, !isWindowOpen() {
                guard (try? await Task.sleep(for: pause)) != nil else { return }
                if !isWindowOpen(), !isWindowWaiting() { return }
            }
        }
    }

    static func isWaiting(in app: NSApplication) -> Bool {
        app.isHidden || app.windows.contains { $0.isMiniaturized || ($0.isVisible && $0.canBecomeMain) }
    }
}
