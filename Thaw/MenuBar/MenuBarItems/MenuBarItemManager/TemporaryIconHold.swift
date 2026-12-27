//
//  TemporaryIconHold.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// Postpones restoring the saved layout while macOS shows a temporary icon.
///
/// While a Shortcut runs, macOS shows an ownerless Control Center icon and
/// sends items moved into a hidden section back. A Live Activity looks the
/// same but stays, so an icon only counts until it is as old as the limit.
@MainActor
final class TemporaryIconHold {
    static let limit: Duration = .seconds(5)

    /// Whether an apply was postponed and hasn't run yet. The next cache pass
    /// runs it without a new trigger; until then nothing is saved.
    private(set) var isPostponed = false

    private var firstSeen = [CGWindowID: ContinuousClock.Instant]()
    private var latestPostponement = 0

    /// Records the ownerless icons now in the menu bar and returns how long to
    /// wait because of the newest one, or nil when none is new.
    func remainingWait(
        forIcons windowIDs: [CGWindowID],
        now: ContinuousClock.Instant = .now
    ) -> Duration? {
        firstSeen = Dictionary(
            windowIDs.map { ($0, firstSeen[$0] ?? now) },
            uniquingKeysWith: { first, _ in first }
        )
        guard let newest = firstSeen.values.max(), now - newest < Self.limit else {
            return nil
        }
        return Self.limit - (now - newest)
    }

    /// Postpones an apply. The icon's disappearance starts a cache pass by
    /// itself; recheck covers an icon that stays, an open menu or items without an owner yet.
    ///
    /// An outdated recheck is skipped, not cancelled, because it may be
    /// running the very pass that postpones again.
    func postpone(for wait: Duration, recheck: @escaping @MainActor () async -> Void) {
        isPostponed = true
        latestPostponement += 1
        let postponement = latestPostponement
        Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard let self, isPostponed, postponement == latestPostponement else { return }
            await recheck()
        }
    }

    /// Ends the postponement and returns whether there was one.
    @discardableResult
    func finish() -> Bool {
        defer { isPostponed = false }
        return isPostponed
    }
}
