//
//  LayoutBarContainer+Reflow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension LayoutBarContainer {
    /// Re-runs layout for the container after one arranged view changed size.
    ///
    /// This avoids subscribing the whole container to every image cache update.
    func itemPreferredSizeDidChange(_ itemView: LayoutBarArrangedView) {
        guard arrangedViews.contains(itemView) else {
            return
        }
        animatesNextLayoutPass = false
        reflowViews()
    }

    /// Places every arranged view and republishes the container's size.
    ///
    /// Detaches dropped views, lays the rest end to end centered on the
    /// tallest, and animates moves when animatesNextLayoutPass allows.
    ///
    /// - Parameter previous: The arrangement being replaced. Defaults to the
    ///   current one, for a same-contents pass such as an item changing size.
    func reflowViews(replacing previous: [LayoutBarArrangedView]? = nil) {
        defer {
            // Honor Reduce Motion: reorder slides are decorative.
            animatesNextLayoutPass = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        }

        detachViews(missingFrom: previous ?? arrangedViews)

        let rowHeight = arrangedViews.map(\.bounds.height).max() ?? 0

        // A cluster's grip lives in an empty strip ahead of its first member,
        // so the sweep has to widen there before placing that member.
        let clusters = resolvedGroups()
        let membership = Dictionary(
            clusters.map { ($0.origin, $0.memberIndices) },
            uniquingKeysWith: { first, _ in first }
        )
        let clusterLeaders = Set(clusters.compactMap(\.memberIndices.first))
        let flow = rowFlow(
            widths: arrangedViews.map(\.bounds.width),
            leads: arrangedViews.indices.map { clusterLeaders.contains($0) ? GroupChrome.handleReservation : 0 },
            rowHeight: rowHeight,
            rowWidth: rowWidth
        )
        self.flow = flow

        for (index, arranged) in arrangedViews.enumerated() {
            let slides: Bool
            if subviews.contains(arranged) {
                slides = animatesNextLayoutPass
            } else {
                addSubview(arranged)
                arranged.hasContainer = true
                slides = false
            }

            let band = flow.band(ofRow: flow.row[index], width: 0)
            LayoutBarMotion.place(
                arranged,
                sliding: slides,
                at: CGPoint(x: flow.wrappedX[index], y: band.minY + (rowHeight / 2) - arranged.bounds.midY)
            )
        }

        let heightChanged = sizePins.height.constant != flow.height
        sizePins.width.constant = rowWidth ?? flow.contentWidth
        sizePins.height.constant = flow.height
        if heightChanged {
            enclosingScrollView?.invalidateIntrinsicContentSize()
        }

        // Grips and cluster chrome are both read off the frames the sweep just
        // assigned, so neither can be brought up to date any earlier.
        updateGroupHandles(groups: membership)
        needsDisplay = true
    }

    /// Detaches the views previous held that the current arrangement no longer
    /// wants, and tells each of them it is homeless so a cancelled drag knows to
    /// put it back.
    private func detachViews(missingFrom previous: [LayoutBarArrangedView]) {
        for view in previous where !arrangedViews.contains(view) {
            view.removeFromSuperview()
            view.hasContainer = false
        }
    }
}
