//
//  NotShownOnBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// Visible items macOS does not actually draw on the bar.
///
/// MenuBarAgent can record an item's position and still lay it out under
/// another item or off the bar. Decided from geometry alone.
nonisolated enum NotShownOnBar {
    /// Distinguishes definite parking from symmetric overlap between two normal-width items.
    enum ParkingEvidence: Equatable, Sendable {
        /// Seated on its own frame on the active display's bar.
        case none
        /// Definitely not drawn: parked at x == -1, zero/invalid size, off every bar,
        /// or covered by macOS's native overflow indicator.
        case definite
        /// On-bar with valid dimensions, but overlapping a visible peer's frame.
        case overlap
        /// Seated on a different display's menu bar, so not evidence for the active display.
        case otherDisplay
    }

    /// Consecutive cache passes an item has to look unshown before it counts.
    /// A reflow puts items briefly on top of each other; a stuck one stays.
    static let notShownStreakThreshold = 3

    /// Whether item, assigned to Visible, sits where nothing can see it:
    /// on a seat another item already occupies, or off the bar.
    static func looksNotShown(
        _ item: MenuBarItem,
        among peers: [MenuBarItem],
        screens: [CGRect],
        overflowControlBounds: [CGRect] = []
    ) -> Bool {
        guard !item.isControlItem, !item.isSystemClone else { return false }
        guard item.bounds.width > 0, item.bounds.height > 0 else { return true }
        if MenuBarItemGeometry.barScreen(holding: item.bounds, among: screens) == nil {
            return true
        }
        if !overflowControlBounds.isEmpty,
           MenuBarItemGeometry.isFoldedBehindNativeOverflow(item.bounds, overflowBounds: overflowControlBounds)
        {
            return true
        }
        return item.hasPhantomFrame(among: peers)
    }

    /// Whether macOS left a Visible item off the bar for lack of room. macOS 27 parks such an
    /// item at x == -1, and 27.0.1 also lays it on another item's seat behind its overflow arrow.
    static func isLeftOffTheBar(_ item: MenuBarItem, among peers: [MenuBarItem], screens: [CGRect]) -> Bool {
        item.bounds.minX == MenuBarItemGeometry.transientSentinelX || looksNotShown(item, among: peers, screens: screens)
    }

    /// Classifies whether a Visible item is definitely parked off-bar or only overlapping a peer.
    ///
    /// Symmetric overlap between two normal-width items is ambiguous and can occur briefly during
    /// reflows, so persistent deficit learning acts only on `.definite` evidence.
    static func parkingEvidence(
        _ item: MenuBarItem,
        among peers: [MenuBarItem],
        screens: [CGRect],
        activeDisplayBounds: CGRect? = nil,
        overflowControlBounds: [CGRect] = []
    ) -> ParkingEvidence {
        guard !item.isControlItem, !item.isSystemClone else { return .none }
        if item.bounds.minX == MenuBarItemGeometry.transientSentinelX {
            return .definite
        }
        guard item.bounds.width > 0, item.bounds.height > 0 else {
            return .definite
        }
        guard let holdingScreen = MenuBarItemGeometry.barScreen(holding: item.bounds, among: screens) else {
            return .definite
        }
        if let activeDisplayBounds, holdingScreen != activeDisplayBounds {
            return .otherDisplay
        }
        if item.isFoldedBehindNativeOverflow || MenuBarItemGeometry.isFoldedBehindNativeOverflow(item.bounds, overflowBounds: overflowControlBounds) {
            return .definite
        }
        return item.hasPhantomFrame(among: peers) ? .overlap : .none
    }

    /// Advances not-shown streaks using only freshly observed items and peers.
    /// Retained non-fresh items from a partial/merged read preserve their prior streak instead of
    /// incrementing on stale geometry or acting as overlap peers for fresh seated items.
    static func updatedNotShownStreaks(
        previous: [MenuBarItemTag: Int],
        visible: [MenuBarItem],
        screens: [CGRect],
        overflowControlBounds: [CGRect] = [],
        freshCanonicalUIDs: Set<String>? = nil
    ) -> [MenuBarItemTag: Int] {
        let freshVisible: [MenuBarItem] = if let freshCanonicalUIDs {
            visible.filter { freshCanonicalUIDs.contains(MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier)) }
        } else {
            visible
        }
        let peers = freshVisible.filter { item in
            item.bounds.minX != MenuBarItemGeometry.transientSentinelX
                && !MenuBarItemGeometry.isFoldedBehindNativeOverflow(item.bounds, overflowBounds: overflowControlBounds)
        }
        var streaks = [MenuBarItemTag: Int]()
        for item in visible {
            let canonical = MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier)
            if let freshCanonicalUIDs, !freshCanonicalUIDs.contains(canonical) {
                if let prior = previous[item.tag] {
                    streaks[item.tag] = prior
                }
                continue
            }
            if looksNotShown(
                item,
                among: peers,
                screens: screens,
                overflowControlBounds: overflowControlBounds
            ) {
                streaks[item.tag] = (previous[item.tag] ?? 0) + 1
            }
        }
        return streaks
    }

    /// Builds the on-bar peer list for overlap checks on a single display: visible, non-concealed
    /// items (including fixed system items and Thaw's visible control), excluding hidden/stale frames.
    static func visibleOnBarPeers(
        in items: [MenuBarItem],
        on displayBounds: CGRect,
        overflowControlBounds: [CGRect] = [],
        includeVisibleControl: Bool = true,
        freshCanonicalUIDs: Set<String>? = nil,
        isVisibleAndUnconcealed: (MenuBarItem) -> Bool
    ) -> [MenuBarItem] {
        items.filter { item in
            guard !item.isSystemClone, !item.isNativeOverflowControl else { return false }
            guard item.bounds.width > 0, item.bounds.height > 0 else { return false }
            guard item.bounds.minX != MenuBarItemGeometry.transientSentinelX else { return false }
            guard displayBounds.contains(item.bounds.center) else { return false }
            if item.isFoldedBehindNativeOverflow || MenuBarItemGeometry.isFoldedBehindNativeOverflow(item.bounds, overflowBounds: overflowControlBounds) {
                return false
            }
            if item.tag == .visibleControlItem {
                return includeVisibleControl
            }
            if let freshCanonicalUIDs,
               !freshCanonicalUIDs.contains(MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier))
            {
                return false
            }
            return !item.isControlItem && isVisibleAndUnconcealed(item)
        }
    }

    /// Partition of authored-visible profile items into confirmed parked, confirmed seated, and concealed sets.
    struct VisibleLanePartition: Equatable, Sendable {
        let parkedItems: [OverflowDeficits.ParkedItem]
        let seatedCanonicalUIDs: Set<String>
        let seatedWidth: CGFloat
        let concealedCount: Int
    }

    /// Visible-lane items, widths, and display geometry snapshotted for partitioning.
    struct VisibleLaneInput {
        let visibleLive: [MenuBarItem]
        let allItems: [MenuBarItem]
        let visibleControlWidth: CGFloat
        let uidWidths: [String: CGFloat]
        let displayBounds: CGRect
        let screens: [CGRect]
        let overflowControlBounds: [CGRect]
        let isBarSettled: Bool
        var includeVisibleControlPeer = true
        var freshCanonicalUIDs: Set<String>?
        var countsMissingAsFolded = false
    }

    /// Classifies authored-visible items into parked, seated, and already-concealed buckets
    /// using only on-bar, visible, unconcealed peers on the active display.
    ///
    /// macOS can fold Thaw's own icon behind its arrow with the items beside it, and they are then in no fresh snapshot.
    /// `countsMissingAsFolded` says the arrow is up and every owner answered, so an item missing from the snapshot is behind the arrow.
    static func partitionVisibleLane(
        _ input: VisibleLaneInput,
        isAuthoredVisible: (MenuBarItem) -> Bool,
        isConcealed: (MenuBarItem) -> Bool
    ) -> VisibleLanePartition {
        let peers = visibleOnBarPeers(
            in: input.allItems,
            on: input.displayBounds,
            overflowControlBounds: input.overflowControlBounds,
            includeVisibleControl: input.includeVisibleControlPeer,
            freshCanonicalUIDs: input.freshCanonicalUIDs
        ) { item in
            isAuthoredVisible(item) && !isConcealed(item)
        }
        var parkedItems = [OverflowDeficits.ParkedItem]()
        var seatedUIDs = Set<String>()
        var seatedWidth = input.visibleControlWidth
        var concealedCount = 0
        for item in input.visibleLive {
            if isConcealed(item) {
                concealedCount += 1
                continue
            }
            let canonicalUID = MenuBarItemTag.canonicalPersistentIdentifier(item.uniqueIdentifier)
            if let freshCanonicalUIDs = input.freshCanonicalUIDs, !freshCanonicalUIDs.contains(canonicalUID) {
                if input.countsMissingAsFolded, input.isBarSettled, FoldedAbsentees.isMovable(namespace: FoldedAbsentees.namespace(of: canonicalUID)) {
                    parkedItems.append(.init(canonicalUID: canonicalUID, measuredWidth: input.uidWidths[item.uniqueIdentifier] ?? item.bounds.width))
                }
                continue
            }
            let evidence = parkingEvidence(
                item,
                among: peers,
                screens: input.screens,
                activeDisplayBounds: input.displayBounds,
                overflowControlBounds: input.overflowControlBounds
            )
            switch evidence {
            case .definite where input.isBarSettled:
                parkedItems.append(.init(canonicalUID: canonicalUID, measuredWidth: item.bounds.width))
            case .definite, .overlap, .otherDisplay:
                break
            case .none:
                seatedUIDs.insert(canonicalUID)
                seatedWidth += input.uidWidths[item.uniqueIdentifier] ?? 0
            }
        }
        return VisibleLanePartition(
            parkedItems: parkedItems,
            seatedCanonicalUIDs: seatedUIDs,
            seatedWidth: seatedWidth,
            concealedCount: concealedCount
        )
    }
}
