//
//  MenuBarItemManager+OverflowReturning.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

@MainActor
final class OverflowReturnSeats: OverflowPassPart {
    /// macOS can keep rewriting the table, which must not hold an app back for good.
    static let retryAfter: Duration = .seconds(10)

    static let askAgainAfter: Duration = .seconds(5)
    static let askLimit = 24

    private var seatedAt = [String: ContinuousClock.Instant]()
    private var followUp: Task<Void, Never>?

    func due(_ apps: Set<String>, now: ContinuousClock.Instant = .now) -> Set<String> {
        apps.filter { app in seatedAt[app].map { $0.duration(to: now) >= Self.retryAfter } ?? true }
    }

    func noteSeated(_ apps: Set<String>, now: ContinuousClock.Instant = .now) {
        for app in apps {
            seatedAt[app] = now
        }
    }

    /// macOS may still draw the old rows.
    func settling(_ apps: Set<String>, settle: Duration, now: ContinuousClock.Instant = .now) -> Set<String> {
        apps.filter { app in seatedAt[app].map { $0.duration(to: now) < settle } ?? false }
    }

    /// A single request can be dropped, as while automatic writes are paused.
    func ask(after delay: Duration, every interval: Duration = askAgainAfter, _ pass: @escaping @MainActor () -> Void) {
        followUp?.cancel()
        followUp = Task {
            var wait = delay
            for _ in 0 ..< Self.askLimit {
                try? await Task.sleep(for: wait)
                guard !Task.isCancelled else { return }
                pass()
                wait = interval
            }
        }
    }

    func answered() {
        followUp?.cancel()
        followUp = nil
    }

    func cancelTasks() {
        answered()
    }

    nonisolated static func returning(concealed: Set<String>, planned: Set<String>) -> Set<String> {
        Set(concealed.map(MenuBarItemTag.canonicalPersistentIdentifier))
            .subtracting(planned.map(MenuBarItemTag.canonicalPersistentIdentifier))
    }
}

extension MenuBarItemManager {
    /// MenuBarAgent draws an app by the table it last read, so its rows are written a pass ahead.
    func overflowReturnsHeldForSeating(
        planned: Set<String>,
        controller: any MenuBarSectionControlling,
        permit: borrowing StoreWritePermit
    ) -> Set<String> {
        let returning = OverflowReturnSeats.returning(concealed: controller.overflowHiddenIdentifiers, planned: planned)
        let seats: OverflowReturnSeats = overflowPassState.part()
        let apps = Set(returning.map(FoldedAbsentees.namespace))
        // Another pass can run before macOS has read the rows; the app waits for the one asked for.
        let settling = seats.settling(apps, settle: Self.rowWriteSettle)
        guard settling.isEmpty else { return returning.filter { settling.contains(FoldedAbsentees.namespace(of: $0)) } }
        seats.answered()
        let due = seats.due(apps)
        guard !due.isEmpty, seatVisibleRows(ofApps: due, permit: permit) > 0 else { return [] }
        seats.noteSeated(due)
        seats.ask(after: Self.rowWriteSettle) { [weak self] in
            self?.scheduleOverflowRebalance(cause: .nativeOverflowChanged, reason: .externalChange, immediate: true)
        }
        return returning.filter { due.contains(FoldedAbsentees.namespace(of: $0)) }
    }

    func releaseOverflow(controller: any MenuBarSectionControlling, permit: borrowing StoreWritePermit) async -> Bool {
        let apps = Set(controller.overflowHiddenIdentifiers.map(FoldedAbsentees.namespace))
        if !apps.isEmpty, seatVisibleRows(ofApps: apps, permit: permit) > 0 {
            try? await Task.sleep(for: Self.rowWriteSettle)
        }
        return controller.setOverflowHiddenIdentifiers([])
    }
}
