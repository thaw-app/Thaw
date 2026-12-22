//
//  LayoutBarContainer+Groups.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension LayoutBarContainer {
    /// Simple Mode's card radius, mirrored here because this AppKit view does
    /// not import ThawUI (single-source value; see ThawGlass.swift).
    private static let cardRadius: CGFloat = 16

    /// Styling for the background behind a same-bundle cluster, matching
    /// the Thaw Bar's card radius and half-opacity hairline border.
    enum GroupChrome {
        static let cornerRadius: CGFloat = LayoutBarContainer.cardRadius
        static let horizontalPadding: CGFloat = 2
        static let verticalPadding: CGFloat = 1
        static let fillAlpha: CGFloat = 0.10
        static let strokeAlpha: CGFloat = 0.5
        static let strokeWidth: CGFloat = 0.5
        /// Horizontal space reserved to the left of a cluster for its drag handle.
        static let handleReservation: CGFloat = 15
    }

    /// Positions one drag handle per group, reusing the existing handle for a
    /// group that is still present.
    ///
    /// Reused so hover and collapse state survive. One handle carries every
    /// member, adjacent or not, so dragging it gathers them all.
    func updateGroupHandles(groups: [MenuBarItemGroupOrigin: [Int]]) {
        var reusable = groupHandleViews
        var live = [MenuBarItemGroupOrigin: LayoutBarGroupHandleView]()

        for (origin, memberIndices) in groups {
            let views = memberIndices.compactMap { arrangedViews.indices.contains($0) ? arrangedViews[$0] : nil }
            guard let first = views.first else {
                continue
            }
            let memberIdentifiers = views.compactMap { view -> String? in
                if case let .item(item) = view.kind {
                    return item.uniqueIdentifier
                }
                return nil
            }
            guard memberIdentifiers.count >= 2 else {
                continue
            }

            let handle: LayoutBarGroupHandleView
            if let existing = reusable.removeValue(forKey: origin) {
                handle = existing
                handle.memberIdentifiers = memberIdentifiers
            } else {
                handle = LayoutBarGroupHandleView(
                    sourceContainer: self,
                    sourceSection: section,
                    memberIdentifiers: memberIdentifiers
                )
                addSubview(handle)
            }

            let size = LayoutBarGroupHandleView.preferredSize(height: first.frame.height)
            handle.setFrameSize(size)
            handle.setFrameOrigin(
                CGPoint(
                    x: first.frame.minX - GroupChrome.handleReservation + ((GroupChrome.handleReservation - size.width) / 2),
                    y: first.frame.midY - (size.height / 2)
                )
            )
            live[origin] = handle
        }

        // Whatever was not claimed above belongs to a group that no longer exists.
        for (_, stale) in reusable {
            stale.removeFromSuperview()
        }
        groupHandleViews = live
    }

    /// Snapshots the member views of a cluster into a single drag image.
    ///
    /// Composites each member rather than the union rect, which would pull in
    /// non-member neighbours. Also returns the union rect for alignment.
    func snapshotCluster(memberIdentifiers: [String]) -> (image: NSImage, rect: NSRect)? {
        let views = arrangedViews.filter { view in
            if case let .item(item) = view.kind {
                return memberIdentifiers.contains(item.uniqueIdentifier)
            }
            return false
        }
        guard let first = views.first else {
            return nil
        }
        let rect = views.dropFirst()
            .reduce(first.frame) { $0.union($1.frame) }
            .insetBy(dx: -GroupChrome.horizontalPadding, dy: -GroupChrome.verticalPadding)
            .intersection(bounds)
        guard !rect.isNull, !rect.isEmpty else {
            return nil
        }

        let image = NSImage(size: rect.size)
        image.lockFocusFlipped(isFlipped)
        defer { image.unlockFocus() }

        for view in views {
            guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                continue
            }
            view.cacheDisplay(in: view.bounds, to: rep)
            // Position each member relative to the union rect's origin so the
            // composite lines up with where the cluster actually sits.
            let origin = CGPoint(x: view.frame.minX - rect.minX, y: view.frame.minY - rect.minY)
            rep.draw(in: CGRect(origin: origin, size: view.bounds.size))
        }
        return (image, rect)
    }

    /// The groups present among the arranged views: the user's authored groups
    /// first, then automatic same-bundle clusters over whatever is left.
    ///
    /// The single authority for group membership. The badge and opaque slots
    /// are never members. Memoized; the group set is compared here rather than
    /// trusted to the observer alone.
    func resolvedGroups() -> [ResolvedGroup] {
        guard let appState else {
            return []
        }
        let groupSet = appState.itemGroupManager.groupSet
        if let cached = cachedResolvedGroups, cached.groupSet == groupSet {
            return cached.groups
        }
        let tags: [MenuBarItemTag] = arrangedViews.map { view in
            if case let .item(item) = view.kind {
                return item.tag
            }
            return .visibleControlItem
        }
        let groups = MenuBarItemGroupResolver.resolve(tags: tags, groupSet: groupSet)
        cachedResolvedGroups = (groupSet, groups)
        return groups
    }

    /// Member indices per group; members need not be contiguous.
    func groupedMemberIndices() -> [[Int]] {
        resolvedGroups().map(\.memberIndices)
    }

    /// The items currently arranged here, in display order, for menu building.
    ///
    /// Taken from arrangedViews rather than the cache so the menu reasons
    /// about exactly what the user is looking at, including any mid-drag state.
    func orderedItemsForMenu() -> [MenuBarItem] {
        arrangedViews.compactMap { view in
            if case let .item(item) = view.kind {
                item
            } else {
                nil
            }
        }
    }

    /// The arranged views a single drag moves as one block: every member of the
    /// group containing view, in current left-to-right order, or just view
    /// when it belongs to no group.
    ///
    /// The preview moves the whole block so it matches what the drop does.
    func dragUnitViews(for view: LayoutBarArrangedView) -> [LayoutBarArrangedView] {
        guard let index = arrangedViews.firstIndex(of: view) else {
            return [view]
        }
        let indices = MenuBarItemGroupResolver.dragUnitIndices(
            forIndex: index,
            in: resolvedGroups()
        )
        let views = indices.compactMap { arrangedViews.indices.contains($0) ? arrangedViews[$0] : nil }
        return views.isEmpty ? [view] : views
    }
}
