//
//  LayoutBarPaddingView+Placement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension LayoutBarPaddingView {
    /// The layout view's arranged views.
    var arrangedViews: [LayoutBarArrangedView] {
        get { container.arrangedViews }
        set { container.arrangedViews = newValue }
    }

    /// Builds the ordered item list from the layout bar's current visual
    /// arrangement. The visible Thaw control (Thaw.ControlItem.Visible) is
    /// included so a layout-bar drag can commit the icon's new slot; hidden
    /// section dividers stay structural and are omitted.
    static func layoutItemsForPersistence(from arrangedViews: [LayoutBarArrangedView]) -> [MenuBarItem] {
        persistableItems(from: arrangedViews.map(\.kind))
    }

    /// The pure kind-list form, so the expansion rule can be tested without a
    /// view tree, LayoutBarArrangedView.kind is get-only and the concrete
    /// views need an AppState.
    static func persistableItems(from kinds: [LayoutBarArrangedView.Kind]) -> [MenuBarItem] {
        kinds.flatMap { kind -> [MenuBarItem] in
            switch kind {
            case let .item(item):
                if item.isControlItem {
                    return item.tag.matchesVisibleControlItem ? [item] : []
                }
                return [item]
            case .opaqueSlot, .newItemsBadge:
                return []
            }
        }
    }

    func orderedLayoutItems() -> [MenuBarItem] {
        Self.layoutItemsForPersistence(from: arrangedViews)
    }
}

extension LayoutBarPaddingView: LayoutEditSurface {
    var badgeNeighbors: LayoutEdit<MenuBarItem>.BadgeNeighbors? {
        guard let badge = arrangedViews.firstIndex(where: \.isNewItemsBadge) else { return nil }
        let items = arrangedViews.map { view -> MenuBarItem? in
            if case let .item(item) = view.kind { item } else { nil }
        }
        return .init(left: items[..<badge].compactMap(\.self).last, right: items[(badge + 1)...].compactMap(\.self).first)
    }

    func setDimmed(_ isDimmed: Bool) {
        LayoutBarMotion.fade(container, to: isDimmed ? 0.6 : 1.0)
    }

    func resetStabilizingStateIfNeeded() {
        if isStabilizing {
            isStabilizing = false
            setDimmed(false)
            container.acceptsViewUpdates = true
        }
    }
}
