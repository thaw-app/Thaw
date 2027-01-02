//
//  LayoutBarContainer+Rows.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Drag and drop on a bar that wraps: positions are read along the single-row sweep,
/// and the marker is drawn back on the row it belongs to.
extension LayoutBarContainer {
    var wrapsRows: Bool {
        rowWidth != nil
    }

    /// The frame the view at index would have on one row. On one row, its frame.
    func sweepFrame(at index: Int) -> CGRect {
        let frame = arrangedViews[index].frame
        guard wrapsRows, flow.sweepX.indices.contains(index) else { return frame }
        return CGRect(x: flow.sweepX[index], y: frame.minY, width: frame.width, height: frame.height)
    }

    /// Where a point in the window falls along the single-row sweep.
    func sweepX(at windowLocation: NSPoint) -> CGFloat {
        let point = convert(windowLocation, from: nil)
        return wrapsRows ? flow.sweepPosition(at: point) : point.x
    }

    /// Where the drop marker goes, and the band it spans: the whole bar, or one row of it.
    func dropMarker() -> (x: CGFloat, band: CGRect)? {
        if let markerX = groupDropMarkerX {
            guard wrapsRows else { return (markerX, bounds) }
            guard let spot = flow.wrappedPosition(atSweep: markerX) else { return nil }
            return (spot.x, flow.band(ofRow: spot.row, width: bounds.width))
        }
        let gap = arrangedViews.indices.filter { arrangedViews[$0].isDraggingPlaceholder }
        guard let first = gap.first else { return nil }
        guard wrapsRows, flow.row.indices.contains(first) else {
            return LayoutBarDropMarker.x(inGap: gap.map { arrangedViews[$0].frame }).map { ($0, bounds) }
        }
        // A gap that wraps is marked on the row it opens on.
        let line = flow.row[first]
        let onRow = gap.filter { flow.row.indices.contains($0) && flow.row[$0] == line }
        return LayoutBarDropMarker.x(inGap: onRow.map { arrangedViews[$0].frame })
            .map { ($0, flow.band(ofRow: line, width: bounds.width)) }
    }

    /// Lays views of these widths on rows of rowWidth. It keeps the bar's current rows while a drag or the inspector
    /// holds it, so the bars below don't jump under the pointer.
    func rowFlow(widths: [CGFloat], leads: [CGFloat], rowHeight: CGFloat, rowWidth: CGFloat?) -> LayoutBarRowFlow {
        let kept = acceptsViewUpdates ? 1 : flow.rowCount
        // A bar the drag emptied has no item to measure a row by.
        let height = acceptsViewUpdates || rowHeight > 0 ? rowHeight : flow.rowHeight
        return LayoutBarRowFlow(widths: widths, leads: leads, rowHeight: height, rowWidth: rowWidth, minimumRowCount: kept)
    }

    /// The bar's height at a row width, before it lays out at that width.
    func wrappedHeight(rowWidth: CGFloat) -> CGFloat {
        rowFlow(widths: flow.widths, leads: flow.leads, rowHeight: flow.rowHeight, rowWidth: rowWidth).height
    }

    /// Where a drop away from every item lands, in window coordinates: on the first item, so the dropped one
    /// takes the section's left end, as a drop beside a one-row bar's items does. An empty bar takes it anywhere.
    var leadingDropLocation: NSPoint {
        let first = arrangedViews.first { !$0.isNewItemsBadge }?.frame ?? bounds
        return convert(NSPoint(x: first.minX + 1, y: first.midY), to: nil)
    }

    /// The menu bar width the block dragged by view adds here once it lands: its items, as their section held
    /// them when the drag began, unless the block comes from this section.
    func incomingWidth(of view: LayoutBarArrangedView?) -> CGFloat {
        guard let view, case let .item(item) = view.kind, let appState,
              (view.oldContainerInfo?.container ?? view.superview as? LayoutBarContainer)?.section != section
        else { return 0 }
        let order = view.dragStartSectionOrder ?? [item]
        guard let index = order.firstIndex(where: { $0.uniqueIdentifier == item.uniqueIdentifier }) else { return item.bounds.width }
        let groups = MenuBarItemGroupResolver.resolve(tags: order.map(\.tag), groupSet: appState.itemGroupManager.groupSet)
        return MenuBarItemGroupResolver.dragUnitIndices(forIndex: index, in: groups).reduce(0) { total, member in
            total + (order.indices.contains(member) ? order[member].bounds.width : 0)
        }
    }

    /// Points the group marker at the slot a handle drop at windowLocation would take.
    func showGroupDropMarker(at windowLocation: NSPoint) {
        let frames = arrangedViews.indices.filter { !arrangedViews[$0].isNewItemsBadge }.map(sweepFrame(at:))
        let boundary = groupDropDestination(atX: sweepX(at: windowLocation)).boundary
        groupDropMarkerX = LayoutBarDropMarker.x(insertingAt: boundary, among: frames)
    }

    /// The arranged view whose center is closest to xPosition on the single-row sweep; ties go left.
    /// Centers, not edges, so a wide view doesn't swallow its neighbours' slots. excludingBadge
    /// keeps the new-items badge out, so an ordinary drag never shoves it aside.
    func closestView(toX xPosition: CGFloat, excludingBadge: Bool = false) -> LayoutBarArrangedView? {
        arrangedViews.indices
            .filter { !excludingBadge || !arrangedViews[$0].isNewItemsBadge }
            .map { (view: arrangedViews[$0], offset: abs(sweepFrame(at: $0).midX - xPosition)) }
            .min { $0.offset < $1.offset }?
            .view
    }

    /// Splits an ascending index list into its maximal contiguous runs.
    static func contiguousRuns(of indices: [Int]) -> [[Int]] {
        var runs = [[Int]]()
        for index in indices {
            if var last = runs.last, let tail = last.last, index == tail + 1 {
                last.append(index)
                runs[runs.count - 1] = last
            } else {
                runs.append([index])
            }
        }
        return runs
    }
}
