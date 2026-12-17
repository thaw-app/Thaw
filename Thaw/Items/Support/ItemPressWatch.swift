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

    /// Presses still inside ClickAttemptPolicy.pressEndedAppWindow, by the pressed app's pid. Armed
    /// before the press, since the app can quit while the press is still under way.
    private(set) static var pending: [pid_t: (identity: OpenMethodIdentity, at: ContinuousClock.Instant)] = [:]

    /// Notes a coming Accessibility press on an item of the app with pid and returns whether it may go ahead.
    static func begin(
        pid: pid_t,
        identity: OpenMethodIdentity,
        store: LearnedOpenMethods = .standard,
        now: ContinuousClock.Instant = .now
    ) -> Bool {
        guard !store.pressEndsApp(identity) else {
            diagLog.debug("\(identity.key)'s app quit after a press before; not pressing it")
            return false
        }
        pending = pending.filter { ClickAttemptPolicy.pressEndedApp(pressedAt: $0.value.at, now: now) }
        pending[pid] = (identity, now)
        return true
    }

    /// Remembers the item pressed in the app with pid when the app quit right after the press.
    static func noteQuit(pid: pid_t, store: LearnedOpenMethods = .standard, now: ContinuousClock.Instant = .now) {
        guard let press = pending.removeValue(forKey: pid),
              ClickAttemptPolicy.pressEndedApp(pressedAt: press.at, now: now)
        else {
            return
        }
        store.recordPressEndedApp(press.identity)
        diagLog.warning("\(press.identity.key)'s app quit right after a press; it gets real clicks from now on")
    }
}
