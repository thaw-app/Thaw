//
//  MenuBarItemManager+OverflowPictures.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawLayout

/// An app switched off is never drawn again, so an item without a picture by then would keep the app's icon.
/// A kept app's width stays charged, so the planner makes room with other units.
nonisolated enum OverflowPictureGate {
    enum Decision: Equatable {
        case concealWhole
        case keepDrawn(missing: [String])
    }

    static func decision(items: [String], pictured: Set<String>) -> Decision {
        let missing = items.filter { !pictured.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) }
        return missing.isEmpty ? .concealWhole : .keepDrawn(missing: missing)
    }

    /// Photographing an app must not undo a failed-return hold on any of its siblings.
    static func eligibleLane(_ lane: [String], heldReturns: Set<String>) -> [String] {
        let blocked = Set(heldReturns.map { FoldedAbsentees.namespace(of: MenuBarItemTag.canonicalPersistentIdentifier($0)) })
        return lane.filter { !blocked.contains(FoldedAbsentees.namespace(of: MenuBarItemTag.canonicalPersistentIdentifier($0))) }
    }

    /// Keyed by bundle namespace. Thaw's own and Apple's items never count.
    static func appsToKeepDrawn(lane: [String], planned: Set<String>, pictured: Set<String>) -> [String: [String]] {
        let canonicalPlanned = Set(planned.map(MenuBarItemTag.canonicalPersistentIdentifier))
        let byApp = Dictionary(grouping: lane) { FoldedAbsentees.namespace(of: MenuBarItemTag.canonicalPersistentIdentifier($0)) }
        return byApp.filter { app, items in
            FoldedAbsentees.isMovable(namespace: app)
                && items.contains { canonicalPlanned.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) }
                && decision(items: items, pictured: pictured) != .concealWhole
        }
    }

    /// An app kept for a picture nothing can take would hold its room for nothing.
    static func mayKeep(nativeHiding: Bool, canPhotograph: Bool) -> Bool {
        nativeHiding && canPhotograph
    }

    /// With the arrow up the next look has to come soon, or the give-up is tested late.
    static func blockedWait(arrowUp: Bool, current: Duration, longest: Duration) -> Duration {
        arrowUp ? current : longest
    }

    /// How long the arrow may stay up before kept apps are let go.
    static let arrowGiveUp: Duration = .seconds(6)

    /// An arrow that stays up says the bar does not hold the kept apps.
    static func mustGiveUp(arrowUpSince: ContinuousClock.Instant?, now: ContinuousClock.Instant) -> Bool {
        guard let arrowUpSince else { return false }
        return arrowUpSince.duration(to: now) >= arrowGiveUp
    }

    /// Pictures are remembered, so a released app is never kept again.
    static func released(kept: [String: [String]], pictured: Set<String>) -> [String] {
        kept.keys.sorted().filter { decision(items: kept[$0] ?? [], pictured: pictured) == .concealWhole }
    }
}

@MainActor
final class OverflowPictureStore: OverflowPassPart {
    /// Items in the lane by bundle namespace.
    var kept = [String: [String]]()
    /// Outlives the cache's own copy, so an app is not kept again for a trimmed picture.
    var pictured = Set<String>()
    var capture: Task<Void, Never>?
    var awaitsDiskLoad = false
    /// Repeated reasons are logged at info level once.
    var lastFailure: String?
    /// How many items lacked a picture, and since when that count has not dropped.
    var progress = [String: (missing: Int, since: ContinuousClock.Instant)]()
    /// Concealed without pictures for the session.
    var givenUp = Set<String>()
    var arrowUpSince: ContinuousClock.Instant?

    func cancelTasks() {
        capture?.cancel()
    }

    /// One loop at a time. The arrow is timed anew, or an app kept later is given up for the time an earlier one had.
    func startCapture(_ loop: @escaping @MainActor () async -> Void) {
        guard capture == nil else { return }
        arrowUpSince = nil
        capture = Task {
            await loop()
            capture = nil
        }
    }
}

extension MenuBarItemManager {
    private var pictureStore: OverflowPictureStore {
        overflowPassState.part()
    }

    static let keptPictureFirstDelay: Duration = .seconds(1)
    static let keptPictureLongestDelay: Duration = .seconds(60)
    /// An item its app no longer draws, still in the saved order, must not hold the app forever.
    static let keptPictureGiveUp: Duration = .seconds(120)

    /// Not concealed, so a fold of theirs teaches nothing and their return is no return.
    func overflowKeptForPictures() -> Set<String> {
        Set(pictureStore.kept.values.joined().map(MenuBarItemTag.canonicalPersistentIdentifier))
    }

    /// A kept app leaves the lane and its width leaves the budget, so other units make the room.
    func planKeepingAppsForPictures(
        desiredFiltered: [String],
        controlUIDs: ControlUIDs,
        uidWidths: [String: CGFloat],
        availableWidth: CGFloat,
        groups: MenuBarItemGroupPolicy.GroupSet,
        heldReturns: Set<String>,
        plan: (_ desired: [String], _ groups: MenuBarItemGroupPolicy.GroupSet, _ budget: CGFloat, _ kept: Set<String>) -> LayoutSolver.NotchOverflowResult
    ) -> LayoutSolver.NotchOverflowResult {
        let store = pictureStore
        let laneEnd = desiredFiltered.firstIndex(of: controlUIDs.hidden) ?? desiredFiltered.endIndex
        let lane = OverflowPictureGate.eligibleLane(desiredFiltered[..<laneEnd].filter { $0 != controlUIDs.visible }, heldReturns: heldReturns)
        func planning(_ kept: [String: [String]]) -> LayoutSolver.NotchOverflowResult {
            let ids = Set(kept.values.joined())
            let cut = ids.reduce(CGFloat.zero) { $0 + (uidWidths[$1] ?? 0) }
            let trimmed = MenuBarItemGroupPolicy.GroupSet(groups: groups.groups.map { $0.filter { !ids.contains($0) } })
            return plan(desiredFiltered.filter { !ids.contains($0) }, trimmed, max(1, availableWidth - cut), Set(ids.map(MenuBarItemTag.canonicalPersistentIdentifier)))
        }
        guard OverflowPictureGate.mayKeep(nativeHiding: host.isNativeHidingActive(), canPhotograph: ConcealedPrewarmGate.mayReveal(for: appState)) else {
            store.kept = [:]
            return planning([:])
        }
        guard let pictured = picturedIdentifiers(lane) else {
            // Until the image cache has read its file, nothing new is kept and nothing kept is let go.
            store.kept = store.kept.filter { app, _ in lane.contains { FoldedAbsentees.namespace(of: MenuBarItemTag.canonicalPersistentIdentifier($0)) == app } }
            return planning(store.kept)
        }
        // An app the Thaw Bar does not list needs no picture.
        let leaving = HiddenWhenFull.apps()
        let unpictured = OverflowPictureGate.appsToKeepDrawn(lane: lane, planned: Set(lane), pictured: pictured)
            .filter { !store.givenUp.contains($0.key) && !leaving.contains($0.key) }
        var kept = unpictured.filter { store.kept[$0.key] != nil }
        var result = planning(kept)
        // Keeping an app drawn makes the plan conceal other units, which may lack pictures too.
        for _ in 0 ..< unpictured.count {
            let more = OverflowPictureGate.appsToKeepDrawn(lane: lane, planned: Set(result.overflowUIDs), pictured: pictured)
                .filter { kept[$0.key] == nil && !store.givenUp.contains($0.key) && !leaving.contains($0.key) }
            guard !more.isEmpty else { break }
            kept.merge(more) { first, _ in first }
            result = planning(kept)
        }
        noteAppsKeptForPictures(kept, pictured: pictured)
        return result
    }

    /// The kept apps share one arrow time, so an app that joins them times it anew.
    func noteAppsKeptForPictures(_ kept: [String: [String]], pictured: Set<String>) {
        let store = pictureStore
        for app in kept.keys.sorted() where store.kept[app] == nil {
            MenuBarItemManager.diagLog.info("overflow: keeping \(app) on until its \(kept[app]?.count ?? 0) item(s) have pictures")
            store.progress[app] = ((kept[app] ?? []).count(where: { !pictured.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) }), .now)
            store.arrowUpSince = nil
        }
        for app in OverflowPictureGate.released(kept: store.kept, pictured: pictured) where kept[app] == nil {
            MenuBarItemManager.diagLog.info("overflow: \(app) has pictures of its \(store.kept[app]?.count ?? 0) item(s); releasing it to overflow")
        }
        store.kept = kept
    }

    /// Nil while the image cache has not read its file, where a saved picture would read as missing.
    private func picturedIdentifiers(_ lane: [String]) -> Set<String>? {
        guard let cache = appState?.imageCache else { return nil }
        let store = pictureStore
        let remembered = lane.map(MenuBarItemTag.canonicalPersistentIdentifier).allSatisfy {
            store.pictured.contains($0) || !FoldedAbsentees.isMovable(namespace: FoldedAbsentees.namespace(of: $0))
        }
        guard cache.hasLoadedFromDisk, !cache.diskLoad.isInFlight else {
            if remembered {
                return store.pictured
            }
            cache.loadFromDiskIfNeeded()
            if !store.awaitsDiskLoad {
                store.awaitsDiskLoad = true
                Task { [weak self] in
                    await cache.diskLoadTask?.value
                    store.awaitsDiskLoad = false
                    self?.scheduleOverflowRebalance(cause: .nativeOverflowChanged, reason: .externalChange, immediate: true)
                }
            }
            return nil
        }
        store.pictured.formUnion(cache.picturedIdentifiers())
        return store.pictured
    }

    /// Tries back off to once a minute while an app stays undrawn.
    func photographAppsKeptDrawn() {
        let store = pictureStore
        guard !store.kept.isEmpty, let appState else { return }
        store.startCapture { [weak self] in
            await self?.photographKeptApps(appState: appState)
        }
    }

    private func photographKeptApps(appState: AppState) async {
        let store = pictureStore
        var delay = Self.keptPictureFirstDelay
        var attempts = [String]()
        while !Task.isCancelled {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            releasePicturedApps()
            guard !store.kept.isEmpty else { return }
            if await giveUpKeptWhileArrowUp() { return }
            // Ends the keeping within seconds while the arrow is up.
            if store.arrowUpSince != nil { delay = min(delay, .seconds(2)) }
            guard !overflowArrangingHold.isHeld, ConcealedPrewarmGate.mayReveal(for: appState) else {
                delay = OverflowPictureGate.blockedWait(arrowUp: store.arrowUpSince != nil, current: delay, longest: Self.keptPictureLongestDelay)
                continue
            }
            let missing = Set(store.kept.values.joined().map(MenuBarItemTag.canonicalPersistentIdentifier)).subtracting(store.pictured)
            let attempt = await appState.imageCache.photographDrawnTargets(missing, appState: appState)
            attempts.append(attempt.line)
            store.pictured.formUnion(appState.imageCache.picturedIdentifiers())
            if releasePicturedApps(), store.kept.isEmpty { return }
            delay = attempt.captured > 0 ? Self.keptPictureFirstDelay : min(delay * 2, Self.keptPictureLongestDelay)
            if attempts.count >= 4 {
                logKeptPictureAttempts(attempts)
                attempts.removeAll()
            }
        }
    }

    /// See OverflowPictureGate.mustGiveUp.
    private func giveUpKeptWhileArrowUp() async -> Bool {
        let store = pictureStore
        guard let controller = sectionController, let display = itemDisplayID else { return false }
        let isUp = await nativeOverflowUpOnBar(controller, on: display)
        store.arrowUpSince = isUp ? (store.arrowUpSince ?? .now) : nil
        guard OverflowPictureGate.mustGiveUp(arrowUpSince: store.arrowUpSince, now: .now) else { return false }
        for app in store.kept.keys.sorted() {
            MenuBarItemManager.diagLog.info("overflow: macOS's arrow stayed up with \(app) kept drawn for its pictures; concealing it without them")
            store.givenUp.insert(app)
        }
        store.kept = [:]
        store.arrowUpSince = nil
        scheduleOverflowRebalance(cause: .nativeOverflowChanged, reason: .externalChange, immediate: true)
        return true
    }

    private func logKeptPictureAttempts(_ attempts: [String]) {
        let store = pictureStore
        let line = "overflow pictures: \(store.kept.keys.sorted()) still without pictures; per attempt \(attempts)"
        if line != store.lastFailure {
            MenuBarItemManager.diagLog.info("\(line)")
        } else {
            MenuBarItemManager.diagLog.debug("\(line)")
        }
        store.lastFailure = line
    }

    /// Also after ``keptPictureGiveUp`` without a new picture. Asks for the pass that conceals it whole.
    @discardableResult
    private func releasePicturedApps() -> Bool {
        let store = pictureStore
        if let cache = appState?.imageCache {
            store.pictured.formUnion(cache.picturedIdentifiers())
        }
        let released = OverflowPictureGate.released(kept: store.kept, pictured: store.pictured)
        var stalled = [String]()
        for (app, items) in store.kept where !released.contains(app) {
            let missing = items.count(where: { !store.pictured.contains(MenuBarItemTag.canonicalPersistentIdentifier($0)) })
            if let progress = store.progress[app], missing >= progress.missing {
                if progress.since.duration(to: .now) > Self.keptPictureGiveUp { stalled.append(app) }
            } else {
                store.progress[app] = (missing, .now)
            }
        }
        guard !released.isEmpty || !stalled.isEmpty else { return false }
        for app in released {
            MenuBarItemManager.diagLog.info("overflow: \(app) has pictures of its \(store.kept[app]?.count ?? 0) item(s); releasing it to overflow")
            store.kept[app] = nil
        }
        for app in stalled.sorted() {
            MenuBarItemManager.diagLog.info("overflow: \(app) was not drawn for its pictures in \(Self.keptPictureGiveUp); releasing it without them")
            store.kept[app] = nil
            store.givenUp.insert(app)
        }
        scheduleOverflowRebalance(cause: .nativeOverflowChanged, reason: .externalChange, immediate: true)
        return true
    }
}
