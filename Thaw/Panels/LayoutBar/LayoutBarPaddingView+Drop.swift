//
//  LayoutBarPaddingView+Drop.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension LayoutBarPaddingView {
    func performLayoutDrop(_ sender: NSDraggingInfo) -> Bool {
        if let handle = sender.draggingSource as? LayoutBarGroupHandleView {
            return performGroupHandleDrop(handle, sender: sender)
        }

        guard let draggingSource = sender.draggingSource as? LayoutBarArrangedView else {
            container.acceptsViewUpdates = true
            return false
        }

        let sourceContainer = draggingSource.oldContainerInfo?.container
        let result = dropArrangedView(draggingSource, sourceContainer: sourceContainer)
        if result == .snappedBack {
            // Revert the visual state: remove the item from the container it was dropped into
            // and set hasContainer to false so it snaps back to its original container.
            container.handleDrag(sender, phase: .exited)
            draggingSource.hasContainer = false
        }
        if result != .moving {
            finishDrag(draggingSource, sourceContainer: sourceContainer)
        }
        return result == .accepted || result == .moving
    }

    private func dropArrangedView(
        _ view: LayoutBarArrangedView,
        sourceContainer: LayoutBarContainer?
    ) -> LayoutEditRunner.Outcome {
        guard let appState = container.appState else { return .refused }
        let runner = LayoutEditRunner(appState: appState)
        switch view.kind {
        case .opaqueSlot:
            return .refused
        case .newItemsBadge:
            let result = runner.run(.newItemsBadge(.init(neighbors: badgeNeighbors, section: container.section)), on: self) { [weak self] in
                self?.finishDrag(nil, sourceContainer: sourceContainer)
            }
            guard result == .accepted else {
                view.oldContainerInfo = nil
                return result
            }
            sourceContainer?.rebuildViews()
            if sourceContainer !== container {
                container.rebuildViews()
            }
            return .accepted
        case let .item(item):
            let edit = LayoutEdit<MenuBarItem>.ItemDrop(
                item: item,
                order: orderedLayoutItems(),
                place: place(of: view),
                previousOrder: view.dragStartSectionOrder,
                source: sourceContainer?.section ?? container.section,
                section: container.section
            )
            let result = runner.run(.itemDrop(edit), on: self) { [weak self] in
                self?.finishDrag(nil, sourceContainer: sourceContainer)
            }
            if result == .moving {
                view.oldContainerInfo = nil
            }
            return result
        }
    }

    /// The view's place among the items the bar would save, nil when the bar doesn't hold it.
    private func place(of view: LayoutBarArrangedView) -> Int? {
        arrangedViews.firstIndex(of: view).map { index in
            Self.layoutItemsForPersistence(from: Array(arrangedViews[..<index])).count
        }
    }
}
