//
//  PicturePace.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// When pictures that ended are tried again.
nonisolated enum PicturePace {
    static let quickTries = 20

    /// Never given up while the Thaw Bar is open, only tried less often.
    static func retryDelay(afterTries tries: Int) -> Duration {
        tries <= quickTries ? .milliseconds(500) : .seconds(5)
    }

    /// Nobody sees the bar while the displays sleep, the session is away or the screen is locked.
    static func isWatched(mayRunIdleWork: Bool, isScreenLocked: Bool) -> Bool {
        mayRunIdleWork && !isScreenLocked
    }

    static let quietRounds = 10

    /// How many pauses to wait before the next picture. After `quietRounds` that showed no change, pictures come 2 seconds apart.
    static func pauses(unchanged: Int, pause: TimeInterval) -> Int {
        unchanged < quietRounds ? 1 : max(1, Int((2 / pause).rounded()))
    }

    /// False for what ends them on purpose: Native hiding turned off, or the one picture per opening taken.
    /// `wasCutShort` is for pictures that something other than the user ended.
    static func startAgain(refreshes: Bool, wasCutShort: Bool, isNativeHiding: Bool) -> Bool {
        (refreshes || wasCutShort) && isNativeHiding
    }

    /// How many rounds in a row showed no change, by app. The apps take turns too short to reach `quietRounds` in one.
    nonisolated struct Quiet {
        private var unchanged: [String: Int]

        init(apps: [String]) {
            unchanged = Dictionary(apps.map { ($0, 0) }, uniquingKeysWith: { first, _ in first })
        }

        mutating func note(_ app: String, isUnchanged: Bool) {
            unchanged[app] = isUnchanged ? unchanged[app, default: 0] + 1 : 0
        }

        /// An app that is not tried again must not keep the others from slowing down.
        mutating func drop(_ app: String) {
            unchanged[app] = nil
        }

        /// Of the app that changed last: a slow turn of a quiet app would hold up one that still changes.
        var rounds: Int {
            unchanged.values.min() ?? 0
        }
    }
}

extension CoveredBar {
    var isWatched: Bool {
        PicturePace.isWatched(mayRunIdleWork: IdleGate.shared.mayRunIdleWork, isScreenLocked: ScreenLock.isLocked)
    }

    /// An item opened by its shortcut leaves the Thaw Bar open, and whatever ran for it was cancelled.
    func resumePictures() async {
        guard !Task.isCancelled, let contents else { return }
        await present(contents)
    }

    /// For a click that found no cover: willOpen cancelled what ran, and nothing took its place.
    func resumeIfIdle() {
        if task == nil, contents != nil { replaceTask { await $0.resumePictures() } }
    }
}
