//
//  MenuBarItemManager+OverflowReturning.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// Asks for a pass again and again, since one request can be dropped, as while automatic writes are paused.
@MainActor
enum OverflowAsking {
    static let again: Duration = .seconds(5)
    static let limit = 24

    /// Ends when `pass` answers false or the task is cancelled.
    static func run(after delay: Duration, every interval: Duration, _ pass: @MainActor () async -> Bool) async {
        var wait = delay
        for _ in 0 ..< limit {
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled, await pass() else { return }
            wait = interval
        }
    }
}

@MainActor
final class OverflowReturnSeats: OverflowPassPart {
    /// macOS can keep rewriting the table, which must not hold an app back for good.
    static let retryAfter: Duration = .seconds(10)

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

    /// The next pass that brings the app back has to seat its rows again.
    func forget(_ app: String) {
        seatedAt[app] = nil
    }

    /// macOS may still draw the old rows.
    func settling(_ apps: Set<String>, settle: Duration, now: ContinuousClock.Instant = .now) -> Set<String> {
        apps.filter { app in seatedAt[app].map { $0.duration(to: now) < settle } ?? false }
    }

    func ask(after delay: Duration, every interval: Duration = OverflowAsking.again, _ pass: @escaping @MainActor () -> Void) {
        followUp?.cancel()
        followUp = Task {
            await OverflowAsking.run(after: delay, every: interval) {
                pass()
                return true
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
    /// An app shown for a click is held as long as it is shown, or it would jump under its own menu.
    func overflowReturnsHeldForSeating(
        planned: Set<String>,
        controller: any MenuBarSectionControlling,
        permit: borrowing StoreWritePermit
    ) -> Set<String> {
        let returning = OverflowReturnSeats.returning(concealed: controller.overflowHiddenIdentifiers, planned: planned)
        let seats: OverflowReturnSeats = overflowPassState.part()
        let shown = overflowedAppsShown
        let shownNow = returning.filter { shown.contains(FoldedAbsentees.namespace(of: $0)) }
        let apps = Set(returning.map(FoldedAbsentees.namespace)).subtracting(shown)
        let due = seats.due(apps)
        // Another pass can run before macOS has read the rows; the app waits for the one asked for,
        // and so does an app whose rows are still to be written.
        let settling = seats.settling(apps, settle: Self.rowWriteSettle)
        guard settling.isEmpty else {
            let waiting = settling.union(due)
            return returning.filter { waiting.contains(FoldedAbsentees.namespace(of: $0)) }.union(shownNow)
        }
        seats.answered()
        guard !due.isEmpty, seatVisibleRows(ofApps: due, permit: permit) > 0 else { return shownNow }
        seats.noteSeated(due)
        seats.ask(after: Self.rowWriteSettle) { [weak self] in
            self?.scheduleOverflowRebalance(cause: .nativeOverflowChanged, reason: .externalChange, immediate: true)
        }
        return returning.filter { due.contains(FoldedAbsentees.namespace(of: $0)) }.union(shownNow)
    }

    /// The apps overflow conceals that are on the bar for a click or for pictures.
    var overflowedAppsShown: Set<String> {
        let out = appsOutForNow
        guard !out.isEmpty, let controller = sectionController, controller.revealedSection == nil else { return [] }
        let isConcealed = controller.concealmentCheck()
        let shown = managedItems.filter { isOutForNow($0.uniqueIdentifier) && !isConcealed($0) }
        return Set(shown.map(\.tag.namespace.description))
    }

    func releaseOverflow(controller: any MenuBarSectionControlling, permit: borrowing StoreWritePermit) async -> Bool {
        let apps = Set(controller.overflowHiddenIdentifiers.map(FoldedAbsentees.namespace))
        if !apps.isEmpty, seatVisibleRows(ofApps: apps, permit: permit) > 0 {
            try? await Task.sleep(for: Self.rowWriteSettle)
        }
        return setOverflowHidden([], controller: controller)
    }
}

/// Until macOS draws them their places read as free.
nonisolated struct OverflowReturning {
    /// How long macOS takes to draw them, after which the bar is read again.
    static let readAfter: Duration = .seconds(10)
    /// Leaves time for a second read.
    static let settling: Duration = .seconds(17)

    private var times = [String: ContinuousClock.Instant]()

    mutating func note(before: Set<String>, after: Set<String>, at now: ContinuousClock.Instant) {
        let after = Set(after.map(MenuBarItemTag.canonicalPersistentIdentifier))
        for item in after { times[item] = nil }
        for item in Set(before.map(MenuBarItemTag.canonicalPersistentIdentifier)).subtracting(after) { times[item] = now }
    }

    mutating func clear() {
        times.removeAll()
    }

    func items(at now: ContinuousClock.Instant) -> Set<String> {
        Set(times.filter { $0.value.duration(to: now) < Self.settling }.keys)
    }
}

@MainActor
final class OverflowReturningState: OverflowPassPart {
    var returning = OverflowReturning()
    var areDrawn = false
    private var recheck: Task<Void, Never>?
    private var isAsking = false

    /// Ends when `pass` answers false.
    func ask(after delay: Duration, every interval: Duration = OverflowAsking.again, _ pass: @escaping @MainActor () async -> Bool) {
        recheck?.cancel()
        isAsking = true
        recheck = Task { [weak self] in
            await OverflowAsking.run(after: delay, every: interval) {
                guard self?.isAsking == true else { return false }
                return await pass()
            }
        }
    }

    /// With a section always shown no pass is settled, so none would measure the room or end the asking.
    nonisolated static func measuresRoom(nativeHiding: Bool, sectionAlwaysShown: Bool) -> Bool {
        nativeHiding && !sectionAlwaysShown
    }

    func measured() {
        if returning.items(at: .now).isEmpty { isAsking = false }
    }

    func cancelTasks() {
        recheck?.cancel()
    }
}

extension MenuBarItemManager {
    /// While there are any, the bar's free room is not known.
    var overflowReturning: Set<String> {
        let state: OverflowReturningState = overflowPassState.part()
        return state.returning.items(at: .now)
    }

    /// For a click, which reads the drawn bar and not the cache.
    var overflowReturningUndrawn: Set<String> {
        let state: OverflowReturningState = overflowPassState.part()
        return state.areDrawn ? [] : overflowReturning
    }

    /// Overflow passes measure from the cache and still wait.
    func overflowItemsAreDrawn() {
        let state: OverflowReturningState = overflowPassState.part()
        state.areDrawn = true
    }

    func noteOverflowMeasured() {
        let state: OverflowReturningState = overflowPassState.part()
        state.measured()
    }

    @discardableResult
    func setOverflowHidden(_ identifiers: Set<String>, controller: any MenuBarSectionControlling) -> Bool {
        rememberingHandBack(controller) { controller.setOverflowHiddenIdentifiers(identifiers) }
    }

    /// Every change to what overflow conceals goes through here.
    func rememberingHandBack(_ controller: any MenuBarSectionControlling, _ change: () -> Bool) -> Bool {
        let before = controller.overflowHiddenIdentifiers
        let result = change()
        let after = controller.overflowHiddenIdentifiers
        let state: OverflowReturningState = overflowPassState.part()
        state.returning.note(before: before, after: after, at: .now)
        if before != after { state.areDrawn = false }
        // Only Native hiding measures the bar's free room.
        let alwaysShown = controller.revealedSection != nil && appState?.menuBarManager.shouldAlwaysShowHiddenItems == true
        guard OverflowReturningState.measuresRoom(nativeHiding: host.isNativeHidingActive(), sectionAlwaysShown: alwaysShown), !before.isSubset(of: after) else { return result }
        // The cache can still hold the frames the items had while they were off, so the bar is read first.
        state.ask(after: OverflowReturning.readAfter) { [weak self, weak state] in
            guard let self, host.isNativeHidingActive(), !controller.overflowHiddenIdentifiers.isEmpty else { return false }
            let published = cacheCycleState.lastRead.publishedGeneration
            await cacheItemsRegardless(skipRecentMoveCheck: true)
            // Cancelled by another hand-back, which waits for its own read.
            guard !Task.isCancelled else { return false }
            // The read can be skipped, as during a drag, which leaves the cache as old as before.
            guard cacheCycleState.lastRead.isFresh(since: published) else { return true }
            state?.returning.clear()
            scheduleOverflowRebalance(cause: .nativeOverflowChanged, reason: .externalChange, immediate: true)
            return true
        }
        return result
    }
}
