//
//  CoveredBar+Returning.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawAXCore

/// Items handed back count as on their way for a while, so the bar is looked at instead.
extension CoveredBar {
    var isBarWhole: Bool {
        guard manager.overflowRevealRoom.added.isEmpty, manager.overflowReturningUndrawn.isEmpty else { return false }
        let isConcealed = controller.concealmentCheck()
        return manager.managedItems.allSatisfy { item in
            item.isControlItem || item.tag.isSystemItem || controller.authoredSection(for: item.uniqueIdentifier) == .visible
                || isConcealed(item) || !HeldItemReveals.mayConceal(item.uniqueIdentifier, holds: .current)
        }
    }

    /// By a module, which shows it until it lets go.
    func isHeld(_ item: MenuBarItem) -> Bool {
        [item.uniqueIdentifier, item.canonicalIdentifier].contains { !HeldItemReveals.mayConceal($0, holds: .current) }
    }

    func awayWidth(besides listed: [MenuBarItem]) -> CGFloat {
        manager.overflowRevealRoom.added.union(manager.overflowReturningUndrawn).subtracting(listed.map(\.canonicalIdentifier))
            .reduce(0) { $0 + manager.overflowChargedWidth($1) + OverflowSlackCheck.gapPerItem }
    }

    /// By the name their items are listed under.
    func hiddenApps() -> Set<String> {
        let items = manager.managedItems.filter { !$0.isControlItem && !$0.tag.isSystemItem }
        let isConcealed = controller.concealmentCheck()
        return Set(items.filter(isConcealed).map(\.tag.namespace.description))
            .subtracting(items.filter { !isConcealed($0) }.map(\.tag.namespace.description))
    }

    func waitForWholeBar(every interval: Duration) async {
        var last: [MenuBarAgentWindow.Entry]?
        while !Task.isCancelled, cover == nil, !isBarWhole {
            let entries = await returnedEntries()
            // Twice alike: an item is listed a moment before it has its place.
            if let entries, entries == last {
                manager.overflowItemsAreDrawn()
                if isBarWhole { return }
            }
            last = entries
            try? await Task.sleep(for: interval)
        }
    }

    /// Nil until all items on their way back are on it.
    private func returnedEntries() async -> [MenuBarAgentWindow.Entry]? {
        let returning = manager.overflowReturningUndrawn
        guard manager.overflowRevealRoom.added.isEmpty, !returning.isEmpty,
              let entries = await LiveMenuBarCaptureReader().drawnBarOnDisplay(CGDisplayBounds(Bridging.activeMenuBarDisplayID)),
              Self.areDrawn(returning, in: entries, bundle: { NSRunningApplication(processIdentifier: $0)?.itemOwnerName })
        else { return nil }
        return entries
    }

    nonisolated static func areDrawn(_ identifiers: Set<String>, in entries: [MenuBarAgentWindow.Entry], bundle: (pid_t) -> String?) -> Bool {
        guard !entries.contains(where: \.isOverflowIndicator) else { return false }
        let drawn = Dictionary(grouping: entries.filter { $0.frame.width > 4 }) { bundle($0.ownerPID) ?? "" }
        return Dictionary(grouping: identifiers, by: FoldedAbsentees.namespace).allSatisfy { app, items in (drawn[app]?.count ?? 0) >= items.count }
    }
}

extension CoveredBar {
    /// Read beneath the cover, the items stood elsewhere, and the Thaw Bar would hang from the wrong place.
    func reread(after cover: CoverSession) {
        // A clicked item stays on the bar for now, which moves the icon for real.
        uncovered = cover.isHandedOver ? nil : cover
        let place = uncovered?.anchorIcon?.cachedBounds
        rereading?.cancel()
        rereading = Task { [weak self, manager] in
            // A read that began beneath the cover can replace this one; the icon's place tells.
            for _ in 0 ..< Self.rereadLimit {
                await manager.cacheItemsRegardless(skipRecentMoveCheck: true)
                guard !Task.isCancelled else { return }
                guard let place, let now = manager.managedItems.first(matching: .visibleControlItem)?.bounds, abs(now.minX - place.minX) >= 1.5 else { break }
                try? await Task.sleep(for: .milliseconds(300))
            }
            if !Task.isCancelled { self?.uncovered = nil }
        }
    }

    private static let rereadLimit = 4

    /// Nil when the cache can be used.
    func itemFrames(on displayID: CGDirectDisplayID) -> [CGRect]? {
        guard let shown = cover ?? uncovered, !shown.isHandedOver else { return nil }
        return shown.itemFrames(on: displayID)
    }
}

// MARK: - Putting the bar back

extension CoveredBar {
    func concealRevealed() {
        // Only the first was shown; its app draws the others along with it.
        if let shown = revealed.first {
            controller.concealTemporarilyRevealedItemUnlessHeld(shown.uniqueIdentifier)
            // A held item keeps its app on the bar, so the covers must not wait for that app to go.
            if revealed.contains(where: { isHeld($0) }) { cover?.shownApps.remove(shown.tag.namespace.description) }
        }
        revealed = []
    }

    /// In a task of its own: a bar reopened meanwhile must not cut it short.
    func handBackRoom() async {
        cover?.returningApps.formUnion(manager.overflowRevealRoom.added.map(FoldedAbsentees.namespace))
        await Task { [manager, controller] in await manager.returnRevealRoomNow(controller: controller) }.value
    }

    /// Does nothing once a click has both.
    func returnEverything() async {
        concealRevealed()
        if manager.overflowRevealRoom.isOwnedByCover { await handBackRoom() }
    }

    func putBack() async {
        guard !leavesBarToShownItem() else { return }
        let ownsRoom = manager.overflowRevealRoom.isOwnedByCover
        concealRevealed()
        if ownsRoom { await handBackRoom() }
        guard let cover else { return }
        let start = ContinuousClock.now
        let isValid = { self.mayStay(cover) }
        let isRestored = await cover.waitForItems(while: isValid)
        if isRestored { manager.overflowItemsAreDrawn() }
        await cover.waitForSlide(while: isValid)
        guard !Task.isCancelled else { return }
        diagLog.debug("uncovering the bar after \(start.duration(to: .now)), restored: \(isRestored)")
        uncover()
        if ownsRoom { manager.scheduleOverflowRebalance(cause: .nativeOverflowChanged, reason: .externalChange, immediate: true) }
    }

    func uncover() {
        manager.overflowRevealRoom.knownFree = nil
        // Nothing may stay away or shown without a cover that will put it right.
        if manager.overflowRevealRoom.isOwnedByCover || !revealed.isEmpty {
            Task { [appState] in
                await returnEverything()
                withExtendedLifetime(appState) { /* Only keeps appState alive to here. */ }
            }
        }
        // A waiting task may hold the old covers for a moment, so they go now.
        guard let cover else { return }
        cover.close()
        self.cover = nil
        reread(after: cover)
    }
}
