//
//  LayoutRoom.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// How much more the menu bar can show on the display the Layout bars show, for Visible's heading.
nonisolated enum LayoutRoom: Equatable {
    /// Room for about this many more items as wide as a typical Visible item.
    case roomFor(Int)
    case full
    /// macOS is leaving items off the bar, or would once the drag under way lands.
    case overflowing

    /// The room between the frontmost app's menus, or the notch, and the leftmost Visible item macOS draws on
    /// capacity's display, counted in the drawn items' median width, less incomingWidth while a drag heads for
    /// Visible. Nil when the display, its menus or its items can't be read.
    static func estimate(
        capacity: MenuBarCapacitySnapshot?,
        visibleItems: [MenuBarItem],
        notDrawn: Set<MenuBarItemTag>,
        incomingWidth: CGFloat = 0,
        isOutOfRoom: Bool
    ) -> Self? {
        if isOutOfRoom {
            return .overflowing
        }
        guard let capacity else { return nil }
        let display = capacity.displayBounds
        let drawn = visibleItems.filter { item in
            item.tag != .controlCenter && !notDrawn.contains(item.tag) && item.bounds.width > 0 && display.contains(item.bounds.center)
        }
        guard let leftmost = drawn.map(\.bounds.minX).min() else { return nil }
        // Everything from the leftmost drawn item on is taken, whoever draws it.
        let taken = CGRect(x: leftmost, y: display.minY, width: display.maxX - leftmost, height: 1)
        guard let room = capacity.availableWidth(applicationMenus: .visible, reserving: [taken]) else { return nil }
        let widths = drawn.map(\.bounds.width).sorted()
        let left = room - incomingWidth
        guard left >= 0 else { return .overflowing }
        let count = Int(left / widths[widths.count / 2])
        return count > 0 ? .roomFor(count) : .full
    }

    /// The estimate for the display the item inventory was read on.
    @MainActor
    static func live(appState: AppState, incomingWidth: CGFloat, isOutOfRoom: Bool) -> Self? {
        let manager = appState.itemManager
        let capacity = manager.itemDisplayID.flatMap(NSScreen.screen(for:)).map { screen in
            MenuBarCapacitySnapshot.capture(
                on: screen,
                items: manager.managedItems,
                overflowControlBounds: appState.menuBarManager.sectionController.nativeOverflowControlBounds(on: screen.displayID)
            )
        }
        return estimate(
            capacity: capacity,
            visibleItems: manager.managedItems(for: .visible),
            notDrawn: manager.itemsNotShownOnBarTags,
            incomingWidth: incomingWidth,
            isOutOfRoom: isOutOfRoom
        )
    }

    /// The most items the heading counts. Past it the number says nothing a person can use.
    static let mostCounted = 12

    var text: LocalizedStringResource {
        switch self {
        case let .roomFor(count) where count > Self.mostCounted:
            Self.plenty
        case let .roomFor(count):
            LocalizedStringResource(
                "Room for about \(count) more",
                comment: "Beside the Visible section's item count in Layout: about how many more items fit in the menu bar"
            )
        case .full:
            LocalizedStringResource("Menu bar full", comment: "Beside the Visible section's item count in Layout: no more items fit in the menu bar")
        case .overflowing:
            LocalizedStringResource(
                "Some items don’t fit",
                comment: "Beside the Visible section's item count in Layout: macOS leaves items off the menu bar, or would after the drop"
            )
        }
    }

    /// The same in a line short enough for the narrow column beside the bars on one surface.
    var shortText: LocalizedStringResource {
        switch self {
        case let .roomFor(count) where count > Self.mostCounted:
            Self.plenty
        case let .roomFor(count):
            LocalizedStringResource(
                "About \(count) more",
                comment: "Under the Visible section's item count in Layout, in a narrow column: about how many more items fit in the menu bar. Keep it very short."
            )
        case .full:
            text
        case .overflowing:
            LocalizedStringResource(
                "Some don’t fit",
                comment: "Under the Visible section's item count in Layout, in a narrow column: macOS leaves items off the menu bar, or would after the drop. Keep it very short."
            )
        }
    }

    private static let plenty = LocalizedStringResource(
        "Plenty of room",
        comment: "With the Visible section's item count in Layout: many more items fit in the menu bar"
    )
}
