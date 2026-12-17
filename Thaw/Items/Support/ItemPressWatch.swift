//
//  ItemPressWatch.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// Keeps Thaw from pressing an item whose app quit right after a press, as PixelSnap 2 does:
/// such an item gets only real clicks from then on.
enum ItemPressWatch {
    private static let diagLog = DiagLog(category: "ItemPressWatch")

    /// The last press: whose app it went to, and when.
    private(set) static var last: (pid: pid_t, identity: OpenMethodIdentity, at: ContinuousClock.Instant)?

    /// Notes a coming Accessibility press on an item of the app with pid and returns whether it may go ahead.
    static func begin(pid: pid_t, identity: OpenMethodIdentity, store: LearnedOpenMethods = .standard) -> Bool {
        guard !store.pressEndsApp(identity) else {
            diagLog.debug("\(identity.key)'s app quit after a press before; not pressing it")
            return false
        }
        last = (pid, identity, .now)
        return true
    }

    /// Remembers the last pressed item when the app that quit is its own and quit right after the press.
    static func noteQuit(pid: pid_t, store: LearnedOpenMethods = .standard, now: ContinuousClock.Instant = .now) {
        guard let last, ClickAttemptPolicy.pressEndedApp(pressedPID: last.pid, pressedAt: last.at, quitPID: pid, now: now) else {
            return
        }
        self.last = nil
        store.recordPressEndedApp(last.identity)
        diagLog.warning("\(last.identity.key)'s app quit right after a press; it gets real clicks from now on")
    }
}
