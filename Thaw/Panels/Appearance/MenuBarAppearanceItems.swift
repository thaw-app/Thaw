//
//  MenuBarAppearanceItems.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import ThawAXCore

@MainActor
enum MenuBarAppearanceItems {
    struct Snapshot {
        let items: [MenuBarItem]
        let readAt: ContinuousClock.Instant
        /// The bar as MenuBarAgent drew it at this read, or nil when that could not be told.
        var drawnBar: [MenuBarAgentWindow.Entry]?
    }

    /// Whether one of the owner's entries sits over item. macOS 27 hides per app,
    /// so an app with one icon in Visible keeps its hidden icons on the bar.
    nonisolated static func isDrawn(_ item: MenuBarItem, in bar: [MenuBarAgentWindow.Entry]?) -> Bool {
        guard let bar else { return false }
        return bar.contains { entry in
            (entry.ownerPID == item.ownerPID || entry.ownerPID == item.sourcePID)
                && entry.frame.minX <= item.bounds.midX && item.bounds.midX < entry.frame.maxX
        }
    }

    static func geometry(
        from snapshot: Snapshot,
        on screenFrame: CGRect,
        displayBounds: [CGRect],
        context: MenuBarSplitPillGeometry.TrailingPillContext
    ) -> MenuBarGeometryRefresh.Snapshot {
        let items = snapshot.items.filter {
            MenuBarItemGeometry.barScreen(holding: $0.bounds, among: displayBounds) != nil
        }
        var context = context
        context.isDrawn = { isDrawn($0, in: snapshot.drawnBar) }
        context.displayBounds = displayBounds
        func mirroredFrame(_ frame: CGRect) -> CGRect {
            MirroredBarGeometry.frame(frame, on: screenFrame, displayBounds: displayBounds)
        }
        // AX reports one bar's frames even when macOS draws its status items on every display.
        // Apply section/parking policy before translating drawing bounds, not managed item identities.
        let bounds = MenuBarSplitPillGeometry.trailingPillBounds(
            from: items,
            screenFrame: screenFrame,
            context: context,
            mapBounds: mirroredFrame
        )
        let sourceScreens = Set(items.compactMap {
            MenuBarItemGeometry.barScreen(holding: $0.bounds, among: displayBounds)
        })
        let isRevealingHidden = context.revealedSection == .hidden
            || context.revealedSection == .alwaysHidden
        return MenuBarGeometryRefresh.Snapshot(
            itemBounds: bounds,
            chevronFrame: isRevealingHidden
                ? .zero
                : (items.first(where: { $0.tag.matchesVisibleControlItem }).map { mirroredFrame($0.bounds) } ?? .zero),
            sourceScreenFrame: sourceScreens.count == 1 ? sourceScreens.first : nil,
            readAt: snapshot.readAt
        )
    }

    @concurrent
    nonisolated static func readDrawnBar(on screenFrame: CGRect) async -> [MenuBarAgentWindow.Entry]? {
        AXPrimitives.menuBarAgentSettledEntries(onDisplay: screenFrame, messagingTimeout: 0.05)
    }

    /// MenuBarAgent knows which items actually left before their owners report new frames.
    /// Only use its bar to tighten the existing pill during conceal, not to open or move it.
    static func concealedGeometry(
        from bar: [MenuBarAgentWindow.Entry],
        on screenFrame: CGRect,
        narrowerThan previousBounds: [CGRect],
        ownPID: pid_t
    ) -> MenuBarGeometryRefresh.Snapshot? {
        let displayBounds = [screenFrame]
        let bounds = bar.compactMap { entry -> CGRect? in
            let frame = entry.frame
            // An invisible Thaw control can still reserve one point in the bar.
            if entry.ownerPID == ownPID, frame.width <= 1 {
                return nil
            }
            return MenuBarItemGeometry.barScreen(holding: frame, among: displayBounds) == nil ? nil : frame
        }
        guard let oldEdge = previousBounds.map(\.minX).min(),
              let drawnEdge = bounds.map(\.minX).min(), drawnEdge > oldEdge
        else { return nil }
        return .init(itemBounds: bounds, chevronFrame: .zero, sourceScreenFrame: screenFrame)
    }

    /// The last owner read and the bar it described. Shared, since every display's overlay asks about
    /// the same bar.
    @MainActor
    final class Memo {
        static let shared = Memo()
        fileprivate var last: (bar: [MenuBarAgentWindow.Entry], owners: Set<pid_t>, items: [MenuBarItem])?

        /// Drops the last read, so the next one asks the owners again.
        func forget() {
            last = nil
        }
    }

    private static let diagLog = DiagLog(category: "MenuBarAppearanceItems")

    /// Forgets the last read and calls refresh after a wake or unlock, since a read kept from before
    /// can hold frames off the bar.
    static func rereadOnWake(
        center: NotificationCenter = NSWorkspace.shared.notificationCenter,
        memo: Memo = .shared,
        refresh: @escaping @MainActor () -> Void
    ) -> AnyCancellable {
        wakePublisher(center: center).sink { _ in
            MainActor.assumeIsolated {
                memo.forget()
                refresh()
            }
        }
    }

    /// Fires when the screens wake or the session becomes active again, on the main run loop.
    static func wakePublisher(
        center: NotificationCenter = NSWorkspace.shared.notificationCenter
    ) -> AnyPublisher<Void, Never> {
        center.publisher(for: NSWorkspace.screensDidWakeNotification)
            .merge(with: center.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification))
            .map { _ in /* Only the event matters, not its notification. */ }
            .receive(on: RunLoop.main)
            .eraseToAnyPublisher()
    }

    /// Whether every owner the bar draws and the read asked has an item on a bar. A read taken
    /// while the screen sleeps can put every frame off the bar.
    /// An empty bar can't vouch for any read.
    nonisolated static func matchesDrawnBar(
        _ items: [MenuBarItem],
        bar: [MenuBarAgentWindow.Entry],
        asked owners: Set<pid_t>,
        displayBounds: [CGRect]
    ) -> Bool {
        guard !bar.isEmpty else { return false }
        let onBar = items.filter { MenuBarItemGeometry.barScreen(holding: $0.bounds, among: displayBounds) != nil }
        return Set(bar.map(\.ownerPID)).intersection(owners).allSatisfy { owner in
            onBar.contains { $0.ownerPID == owner || $0.sourcePID == owner }
        }
    }

    /// What the app already knows about the bar's items before a read.
    struct PriorItems {
        let knownItems: [MenuBarItem]
        let onScreenSnapshot: OnScreenItemSnapshot?
        let minimumReadTime: ContinuousClock.Instant?
    }

    /// - Parameters:
    ///   - prior: The managed items, the recent on-screen snapshot, and the earliest read time it may answer for.
    ///   - drawnBar: The bar as MenuBarAgent draws it now, or nil when that cannot be told. One read
    ///     of one process, where asking the owners is one read per app.
    ///   - memo: Where the last owner read is kept. With a bar that has not moved since, and the same
    ///     owners to ask, that read is still true and the owners are not asked again.
    static func read(
        prior: PriorItems,
        drawnBar: () async -> [MenuBarAgentWindow.Entry]? = { nil },
        memo: Memo? = nil,
        displayBounds: [CGRect] = NSScreen.allDisplayBoundsCG,
        readOwners: (Set<pid_t>) async -> [MenuBarItem]?,
        discover: () async -> [MenuBarItem]
    ) async -> Snapshot? {
        let readAt = ContinuousClock.now
        let recentItems = prior.onScreenSnapshot?.items ?? []
        let recentOwners = Set(recentItems.map { $0.sourcePID ?? $0.ownerPID })
        let owners = recentOwners.union(prior.knownItems.map { $0.sourcePID ?? $0.ownerPID })
        // Read before the owners are asked: a bar that moves in between leaves the memo describing
        // the older bar, so the next read sees a difference and asks again.
        let bar = await drawnBar()
        // Recent truncated or concealed snapshots can omit owners whose icons are about to appear.
        if owners.isSubset(of: recentOwners),
           let recentAt = prior.onScreenSnapshot?.timestamp,
           recentAt.duration(to: readAt) < .milliseconds(200),
           prior.minimumReadTime.map({ recentAt >= $0 }) ?? true
        {
            return Snapshot(items: recentItems, readAt: recentAt, drawnBar: bar)
        }
        if !owners.isEmpty {
            if let bar, let last = memo?.last, last.bar == bar, last.owners == owners,
               matchesDrawnBar(last.items, bar: bar, asked: owners, displayBounds: displayBounds)
            {
                return Snapshot(items: last.items, readAt: readAt, drawnBar: bar)
            }
            guard let fresh = await readOwners(owners) else { return nil }
            memo?.last = bar.flatMap { bar in
                if matchesDrawnBar(fresh, bar: bar, asked: owners, displayBounds: displayBounds) {
                    return (bar, owners, fresh)
                }
                diagLog.debug("appearance items: read has drawn owners off the bar; not keeping it")
                return nil
            }
            return Snapshot(items: fresh, readAt: readAt, drawnBar: bar)
        }
        return await Snapshot(items: discover(), readAt: readAt, drawnBar: bar)
    }
}
