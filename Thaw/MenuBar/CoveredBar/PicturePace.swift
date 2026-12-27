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

    /// Taking a picture means showing the app and hiding it again, so one this recent is not taken again.
    static let freshFor: Duration = .seconds(60)

    /// False for what ends them on purpose: Native hiding turned off, or every app photographed.
    /// `wasCutShort` is for pictures that something other than the user ended.
    static func startAgain(wasCutShort: Bool, isNativeHiding: Bool) -> Bool {
        wasCutShort && isNativeHiding
    }

    /// When each app was last photographed, kept from one opening of the Thaw Bar to the next.
    nonisolated struct Taken {
        /// So a bar that cannot be covered for a while is not tried without a pause.
        static let shortestWait: Duration = .seconds(5)

        private var times: [String: ContinuousClock.Instant] = [:]

        mutating func note(_ app: String, at now: ContinuousClock.Instant = .now) {
            times[app] = now
        }

        func isDue(_ app: String, at now: ContinuousClock.Instant = .now) -> Bool {
            times[app].map { now - $0 >= PicturePace.freshFor } ?? true
        }

        /// How long until one of `apps` is due. Nil when none of them was photographed.
        func wait(for apps: [String], at now: ContinuousClock.Instant = .now) -> Duration? {
            apps.compactMap { times[$0] }.min().map { max(Self.shortestWait, now.duration(to: $0 + PicturePace.freshFor)) }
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

    /// How long until the open Thaw Bar's pictures are taken again. Nil for never.
    func renewal() -> Duration? {
        guard appState.imageCache.configuration.iconRefreshInterval > 0, manager.host.isNativeHidingActive(), !readers.areInUse()
        else { return nil }
        return taken.wait(for: shownApps)
    }

    /// For a click that found no cover: willOpen cancelled what ran, and nothing took its place.
    func resumeIfIdle() {
        if task == nil, contents != nil { replaceTask { await $0.resumePictures() } }
    }
}
