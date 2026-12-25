//
//  LayoutGroupMemberMoves.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawUI

/// Putting a group's items in order must not need ungrouping.
enum LayoutGroupMemberDrag {
    /// Over the group's own stretch of the bar, and not over another item.
    nonisolated static func isInside(_ x: CGFloat, members: [ClosedRange<CGFloat>], others: [ClosedRange<CGFloat>], slack: CGFloat) -> Bool {
        guard let low = members.map(\.lowerBound).min(), let high = members.map(\.upperBound).max() else { return false }
        return (low - slack ... high + slack).contains(x) && !others.contains { $0.contains(x) }
    }

    /// The places that move with the one at index: itself inside its group, the whole group once it has left.
    nonisolated static func unit(of index: Int, members: [Int], inside: Bool) -> [Int] {
        members.count > 1 && !inside ? members : [index]
    }

    /// The order with the item at index put before or after the one at target, by the same rule.
    /// A target in another group stands for that whole group, since nothing can be put between its items.
    nonisolated static func order<Item>(
        _ items: [Item],
        moving index: Int,
        members: [Int],
        nextTo target: Int,
        after: Bool,
        targetMembers: [Int] = []
    ) -> [Item] {
        var place = after ? target + 1 : target
        if targetMembers.count > 1, !targetMembers.contains(index), let low = targetMembers.min(), let high = targetMembers.max() {
            place = after ? high + 1 : low
        }
        return MenuBarItemGroupResolver.placeBlock(
            items,
            memberIndices: unit(of: index, members: members, inside: members.contains(target)),
            toIndexInOriginal: place
        )
    }

    /// Nil at the group's end.
    nonisolated static func nudged<Item>(_ items: [Item], at index: Int, members: [Int], left: Bool) -> [Item]? {
        let places = members.filter(items.indices.contains).sorted()
        guard let place = places.firstIndex(of: index) else { return nil }
        let next = left ? place - 1 : place + 1
        guard places.indices.contains(next) else { return nil }
        var result = items
        result.swapAt(index, places[next])
        return result
    }
}

extension LayoutBarContainer {
    /// The views this drag update moves. Nil for the update that puts the group's order back.
    func groupDragUnit(of source: LayoutBarArrangedView, at cursorX: CGFloat) -> [LayoutBarArrangedView]? {
        let group = dragUnitViews(for: source)
        guard group.count > 1, !source.movesGroupWhole, source.oldContainerInfo?.container === self,
              let index = arrangedViews.firstIndex(of: source)
        else { return group }
        let start = source.groupDragStart ?? arrangedViews
        source.groupDragStart = start
        let members = arrangedViews.indices.filter { place in group.contains { $0 === arrangedViews[place] } }
        let ranges = arrangedViews.indices.map { place -> ClosedRange<CGFloat> in
            let frame = sweepFrame(at: place)
            return frame.minX ... frame.maxX
        }
        let inside = LayoutGroupMemberDrag.isInside(
            cursorX,
            members: members.map { ranges[$0] },
            others: ranges.indices.filter { !members.contains($0) }.map { ranges[$0] },
            slack: GroupChrome.handleReservation
        )
        guard LayoutGroupMemberDrag.unit(of: index, members: members, inside: inside).count > 1 else { return [source] }
        source.movesGroupWhole = true
        let isReordered = !start.elementsEqual(arrangedViews) { $0 === $1 }
        guard isReordered, Set(start.map(ObjectIdentifier.init)) == Set(arrangedViews.map(ObjectIdentifier.init)) else { return group }
        arrangedViews = start
        return nil
    }

    /// Leaving the bar is leaving the group, and takes every member out of the bar.
    func noteGroupLeft(by source: LayoutBarArrangedView) {
        source.movesGroupWhole = true
        noteDragUnit(dragUnitViews(for: source).count, of: source)
    }

    /// Only the bar the drag began in knows the whole group. Another bar sees the one item, which must not lower the count.
    func noteDragUnit(_ count: Int, of source: LayoutBarArrangedView) {
        source.dragUnitCount = max(source.dragUnitCount, count)
    }
}

extension LayoutBarKeyboard {
    static func handle(_ event: NSEvent, in view: LayoutBarItemView) -> Bool {
        guard view.isLayoutEditable else {
            return isNavigation(event) && handleKeyDown(event, in: view)
        }
        return handleGroupKey(event, in: view) || handleKeyDown(event, in: view)
    }

    private static func isNavigation(_ event: NSEvent) -> Bool {
        guard event.modifierFlags.isDisjoint(with: [.command, .option, .control]) else { return false }
        return switch KeyCode(rawValue: Int(event.keyCode)) {
        case .leftArrow, .rightArrow, .upArrow, .downArrow, .home, .end, .tab: true
        default: false
        }
    }

    private static func handleGroupKey(_ event: NSEvent, in view: LayoutBarItemView) -> Bool {
        let key = KeyCode(rawValue: Int(event.keyCode))
        guard event.modifierFlags.intersection([.command, .option, .control, .shift]) == [.option, .shift],
              key == .leftArrow || key == .rightArrow, group(around: view) != nil
        else { return false }
        moveWithinGroup(view, direction: key == .leftArrow ? .left : .right)
        return true
    }

    /// Only the moves that lead somewhere.
    static func groupActions(for view: LayoutBarItemView) -> [NSAccessibilityCustomAction] {
        guard let group = group(around: view) else { return [] }
        let moves: [(MoveDirection, String)] = [
            (.left, String(localized: "Move left in group", comment: "VoiceOver action that moves a Layout item one place among its group's items")),
            (.right, String(localized: "Move right in group", comment: "VoiceOver action that moves a Layout item one place among its group's items")),
        ]
        return moves.compactMap { direction, name in
            guard LayoutGroupMemberDrag.nudged(group.items, at: group.index, members: group.members, left: direction == .left) != nil else { return nil }
            return NSAccessibilityCustomAction(name: name) { [weak view] in
                guard let view else { return false }
                return moveWithinGroup(view, direction: direction)
            }
        }
    }

    /// False when nothing moved.
    @discardableResult
    private static func moveWithinGroup(_ view: LayoutBarItemView, direction: MoveDirection) -> Bool {
        guard let container = view.superview as? LayoutBarContainer, let appState = container.appState, let group = group(around: view),
              let order = LayoutGroupMemberDrag.nudged(group.items, at: group.index, members: group.members, left: direction == .left)
        else { return false }
        applySectionOrder(
            order,
            previousOrder: group.items,
            section: container.section,
            appState: appState,
            undoManager: appState.layoutUndo,
            actionName: moveActionName(view.item)
        )
        let name = MenuBarItemTooltip.text(for: view.item, in: appState)
        announce(direction == .left ? String(localized: "Moved \(name) left") : String(localized: "Moved \(name) right"))
        refocusAfterRebuild(tag: view.item.tag, in: container.section, window: view.window)
        return true
    }

    /// Nil for an item in no group.
    private static func group(around view: LayoutBarItemView) -> (items: [MenuBarItem], index: Int, members: [Int])? {
        guard view.isEnabled, let container = view.superview as? LayoutBarContainer, let appState = container.appState else { return nil }
        let items = LayoutBarPaddingView.layoutItemsForPersistence(from: container.arrangedViews)
        guard let index = items.firstIndex(where: { $0.tag == view.item.tag }) else { return nil }
        let members = MenuBarItemGroupResolver.dragUnitIndices(forIndex: index, in: appState.itemGroupManager.resolvedGroups(for: items))
        return members.count > 1 ? (items, index, members) : nil
    }
}
