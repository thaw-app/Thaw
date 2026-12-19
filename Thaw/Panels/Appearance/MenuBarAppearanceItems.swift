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
import ThawAXProvider
import ThawCapture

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
        let bounds = MenuBarSplitPillGeometry.trailingPillBounds(from: items, context: context, mapBounds: mirroredFrame)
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

    static func readOwnerGeometry(
        on displayID: CGDirectDisplayID,
        appState: AppState?,
        notBefore minimumReadTime: ContinuousClock.Instant?,
        refreshOwners: Bool
    ) async -> MenuBarGeometryRefresh.Snapshot? {
        let displayBounds = CGDisplayBounds(displayID)
        let itemManager = appState?.itemManager
        guard let snapshot = await read(
            prior: .init(knownItems: itemManager?.managedItems ?? [], onScreenSnapshot: itemManager?.onScreenItemSnapshot, minimumReadTime: minimumReadTime),
            drawnBar: { await MenuBarItemAXProvider.drawnBarConcurrent() },
            memo: .shared,
            refreshOwners: refreshOwners,
            readOwners: { await MenuBarItemAXProvider.menuBarItemsForAppearanceConcurrent(knownOwners: $0) },
            discover: { await MenuBarItem.getMenuBarItems(on: displayID, resolveSourcePID: false) }
        ), !Task.isCancelled else { return nil }
        let controller = appState?.menuBarManager.sectionController
        return geometry(
            from: snapshot,
            on: displayBounds,
            displayBounds: NSScreen.allDisplayBoundsCG,
            context: .init(revealedSection: controller?.revealedSection, section: { controller?.section(for: $0) ?? .visible })
        )
    }

    @concurrent
    nonisolated static func readVisibleGeometry(
        on displayID: CGDirectDisplayID,
        afterApplicationMenus menuEnd: CGFloat?,
        notch: CGRect?
    ) async -> MenuBarGeometryRefresh.Snapshot? {
        let screenFrame = CGDisplayBounds(displayID)
        let bar = AXPrimitives.menuBarAgentWindowEntries(onDisplay: screenFrame, messagingTimeout: 0.05)
        let canCapture = menuEnd != nil && ScreenCapture.hasCachedScreenRecordingPermission
        let readAgain: @Sendable () -> [MenuBarAgentWindow.Entry]? = {
            AXPrimitives.menuBarAgentWindowEntries(onDisplay: screenFrame, messagingTimeout: 0.05)
        }
        // Only a capture that ran took long enough for the bar to move.
        return await readVisibleGeometry(from: bar, on: screenFrame, barAfterCapture: canCapture ? readAgain : nil) {
            guard canCapture, let menuEnd else { return nil }
            return await ScreenCapture.withOneshotCaptureTicket {
                await ScreenCapture.visibleMenuBarItemBounds(displayID: displayID, menuEnd: menuEnd, notch: notch)
            }
        }
    }

    /// barAfterCapture reads the bar again once a capture has failed: items can move while it runs,
    /// and the geometry returned then is stamped with the time after it.
    nonisolated static func readVisibleGeometry(
        from bar: [MenuBarAgentWindow.Entry]?,
        on screenFrame: CGRect,
        barAfterCapture: (@Sendable () -> [MenuBarAgentWindow.Entry]?)? = nil,
        capture: @Sendable () async -> [CGRect]?
    ) async -> MenuBarGeometryRefresh.Snapshot? {
        guard !Task.isCancelled, let bar else { return nil }
        // A capture can add a recording indicator and push the bar back into overflow.
        // Prefer live placement around the arrows and activities, but only if the read is complete.
        let prefersPlacement = bar.contains { $0.isOverflowIndicator || $0.isTransientIndicator }
        if prefersPlacement, let placed = visibleGeometry(from: bar, on: screenFrame, ownPID: getpid()) {
            return placed
        }
        if let bounds = await capture() {
            return .init(itemBounds: bounds, chevronFrame: .zero, sourceScreenFrame: screenFrame, hasInkBounds: true)
        }
        guard !Task.isCancelled else { return nil }
        if let barAfterCapture {
            // A timed-out reread must not give pre-capture positions a fresh timestamp.
            guard let fresh = barAfterCapture() else { return nil }
            return visibleGeometry(from: fresh, on: screenFrame, ownPID: getpid())
        }
        return prefersPlacement ? nil : visibleGeometry(from: bar, on: screenFrame, ownPID: getpid())
    }

    /// Use the placed children while MenuBarAgent still holds empty placeholders for departing items.
    nonisolated static func visibleGeometry(
        from bar: [MenuBarAgentWindow.Entry],
        on screenFrame: CGRect,
        ownPID: pid_t
    ) -> MenuBarGeometryRefresh.Snapshot? {
        var bounds: [CGRect] = []
        guard MenuBarPlacedStatusEdge.visitPlacedFrames(in: bar, on: screenFrame, ownPID: ownPID, { bounds.append($0) }),
              !bounds.isEmpty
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
        refreshOwners: Bool = false,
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
        if !refreshOwners, owners.isSubset(of: recentOwners),
           let recentAt = prior.onScreenSnapshot?.timestamp,
           recentAt.duration(to: readAt) < .milliseconds(200),
           prior.minimumReadTime.map({ recentAt >= $0 }) ?? true
        {
            return Snapshot(items: recentItems, readAt: recentAt, drawnBar: bar)
        }
        if !owners.isEmpty {
            if !refreshOwners, let bar, let last = memo?.last, last.bar == bar, last.owners == owners,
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
