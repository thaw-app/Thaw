//
//  MenuBarCapacitySnapshot.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

/// A display-specific, horizontal-only view of the space available to menu bar
/// items. AppKit, AX, and Core Graphics agree on global X coordinates even
/// though their Y axes differ, so capacity calculations deliberately ignore Y.
nonisolated struct MenuBarCapacitySnapshot: Equatable, Sendable {
    enum ApplicationMenus: Sendable {
        case visible
        case hidden
    }

    /// The clearance macOS keeps on each horizontal side of a notch.
    static let notchGap: CGFloat = 24

    let displayID: CGDirectDisplayID
    let displayBounds: CGRect
    let notchFrame: CGRect?
    let applicationMenuFrame: CGRect?
    let trailingBoundary: CGFloat?
    let overflowControlBounds: [CGRect]

    @MainActor
    static func capture(
        on screen: NSScreen,
        items: [MenuBarItem],
        overflowControlBounds: [CGRect] = []
    ) -> Self {
        let displayBounds = CGDisplayBounds(screen.displayID)
        let displayItems = items.filter { displayBounds.contains($0.bounds.center) }
        let controlCenters = displayItems.filter { $0.tag == .controlCenter }
        let trailingBoundary: CGFloat? = if controlCenters.isEmpty {
            displayBounds.maxX
        } else if let controlCenter = controlCenters.min(by: { $0.bounds.minX < $1.bounds.minX }),
                  displayBounds.contains(controlCenter.bounds.center)
        {
            controlCenter.bounds.minX
        } else {
            nil
        }

        return Self(
            displayID: screen.displayID,
            displayBounds: displayBounds,
            notchFrame: screen.frameOfNotch,
            applicationMenuFrame: screen.getApplicationMenuFrame(),
            trailingBoundary: trailingBoundary,
            overflowControlBounds: overflowControlBounds
        )
    }

    /// Whether the frontmost app's menu titles have wrapped past the notch.
    ///
    /// A wrapped menu collapses the status-item lane at once, and evicted
    /// items keep stale AX frames, so a drag aimed at them grabs nothing.
    var applicationMenuWrapsPastNotch: Bool {
        guard let notchFrame,
              !notchFrame.isNull,
              !notchFrame.isEmpty,
              notchFrame.maxX.isFinite,
              let applicationMenuFrame,
              !applicationMenuFrame.isNull,
              !applicationMenuFrame.isEmpty,
              applicationMenuFrame.maxX.isFinite
        else {
            return false
        }
        return applicationMenuFrame.maxX > notchFrame.maxX
    }

    /// Reads the live application menu frame and reports whether it wraps
    /// past screen's notch. Bypasses the per-process cache, since an app can
    /// resize its menu without changing PID.
    @MainActor
    static func applicationMenuWrapsPastNotch(on screen: NSScreen) -> Bool {
        guard let notchFrame = screen.frameOfNotch else { return false }
        let snapshot = Self(
            displayID: screen.displayID,
            displayBounds: CGDisplayBounds(screen.displayID),
            notchFrame: notchFrame,
            applicationMenuFrame: screen.getApplicationMenuFrame(bypassCache: true),
            trailingBoundary: nil,
            overflowControlBounds: []
        )
        return snapshot.applicationMenuWrapsPastNotch
    }

    /// Usable width after clipping and unioning occupied intervals, so
    /// overlapping stale and live bounds are not subtracted twice.
    func availableWidth(
        applicationMenus: ApplicationMenus,
        reserving occupiedBounds: [CGRect] = []
    ) -> CGFloat? {
        guard let lanes = lanes(applicationMenus: applicationMenus) else {
            return nil
        }

        let reservations = (occupiedBounds + overflowControlBounds).filter {
            displayBounds.contains($0.center)
        }
        return lanes.reduce(0) { total, lane in
            let laneWidth = lane.upperBound - lane.lowerBound
            return total + max(0, laneWidth - reservedWidth(in: lane, reservations: reservations))
        }
    }

    /// Revealing can also use the space left of the notch through MenuBarAgent's chevron.
    /// Keep the right-only budget for layout repair, which must not put visible items behind it.
    func inlineRevealWidth(applicationMenus: ApplicationMenus) -> CGFloat? {
        guard let rightWidth = availableWidth(applicationMenus: applicationMenus) else { return nil }
        guard let notchFrame else { return rightWidth }
        let menuEnd = applicationMenus == .hidden ? displayBounds.minX : applicationMenuFrame?.maxX ?? displayBounds.minX
        let leftStart = max(menuEnd, displayBounds.minX)
        let leftEnd = notchFrame.minX - Self.notchGap
        guard leftStart < leftEnd else { return rightWidth }
        let reservations = overflowControlBounds.filter { displayBounds.contains($0.center) }
        let combinedWidth = rightWidth + leftEnd - leftStart
        let overflowWidth = reservations.isEmpty ? Self.notchGap : reservedWidth(in: leftStart ..< leftEnd, reservations: reservations)
        return max(rightWidth, combinedWidth - overflowWidth)
    }

    /// The status-item lane nearest Control Center. Beside a notch macOS never lays status items
    /// left of it, however short the menus: what does not fit right of the notch goes behind ».
    private func lanes(applicationMenus: ApplicationMenus) -> [Range<CGFloat>]? {
        guard !displayBounds.isNull,
              !displayBounds.isEmpty,
              displayBounds.minX.isFinite,
              displayBounds.maxX.isFinite,
              let trailingBoundary,
              trailingBoundary.isFinite,
              trailingBoundary > displayBounds.minX,
              trailingBoundary <= displayBounds.maxX
        else {
            return nil
        }

        let menuBoundary: CGFloat
        switch applicationMenus {
        case .hidden:
            menuBoundary = displayBounds.minX
        case .visible:
            guard let applicationMenuFrame,
                  !applicationMenuFrame.isNull,
                  !applicationMenuFrame.isEmpty,
                  applicationMenuFrame.maxX.isFinite
            else {
                return nil
            }
            menuBoundary = max(displayBounds.minX, applicationMenuFrame.maxX)
        }

        guard let notchFrame else {
            let lowerBound = min(max(menuBoundary, displayBounds.minX), trailingBoundary)
            return [lowerBound ..< trailingBoundary]
        }
        guard !notchFrame.isNull,
              !notchFrame.isEmpty,
              notchFrame.minX.isFinite,
              notchFrame.maxX.isFinite
        else {
            return nil
        }

        let rightStart = max(
            notchFrame.maxX + Self.notchGap,
            applicationMenus == .visible ? menuBoundary : displayBounds.minX
        )
        return [min(max(rightStart, displayBounds.minX), trailingBoundary) ..< trailingBoundary]
    }

    private func reservedWidth(
        in lane: Range<CGFloat>,
        reservations: [CGRect]
    ) -> CGFloat {
        let intervals = reservations.compactMap { bounds -> Range<CGFloat>? in
            guard !bounds.isNull,
                  !bounds.isEmpty,
                  bounds.minX.isFinite,
                  bounds.maxX.isFinite
            else {
                return nil
            }
            let lower = max(lane.lowerBound, bounds.minX)
            let upper = min(lane.upperBound, bounds.maxX)
            return lower < upper ? lower ..< upper : nil
        }.sorted { lhs, rhs in
            lhs.lowerBound == rhs.lowerBound
                ? lhs.upperBound < rhs.upperBound
                : lhs.lowerBound < rhs.lowerBound
        }

        guard var current = intervals.first else { return 0 }
        var width: CGFloat = 0
        for interval in intervals.dropFirst() {
            if interval.lowerBound <= current.upperBound {
                current = current.lowerBound ..< max(current.upperBound, interval.upperBound)
            } else {
                width += current.upperBound - current.lowerBound
                current = interval
            }
        }
        return width + current.upperBound - current.lowerBound
    }
}
