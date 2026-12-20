//
//  MenuBarItemGeometry.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// Geometry thresholds for classifying menu bar items that macOS 27 parks
/// off the visible bar band (concealed items retain phantom AX frames far
/// below the bar, or the transient x == -1 sentinel).
public nonisolated enum MenuBarItemGeometry {
    /// Maximum |midY − barMidY| distance from the resolved bar mid-line for
    /// an item to count as on-bar when a live bar reference exists.
    public static let maxDistanceFromBarMidY: CGFloat = 48

    /// Transient AX sentinel X origin reported for items mid-conceal/reveal.
    public static let transientSentinelX: CGFloat = -1

    /// Two on-band frames whose minX differ by less than this share a seat.
    public static let phantomFrameXTolerance: CGFloat = 0.5

    /// The fraction of the narrower frame two on-band items may overlap
    /// horizontally before one of them is a phantom.
    public static let phantomFrameOverlapFraction: CGFloat = 0.5

    /// An overlap narrower than this is sub-point rounding on a scaled
    /// display, never a shared seat.
    public static let phantomFrameMinimumOverlap: CGFloat = 4

    /// A peer narrower than this is a collapsed divider or a concealed
    /// item's sliver, not a glyph anything could be drawn under.
    public static let phantomFramePeerMinimumWidth: CGFloat = 8

    /// Whether a CG-global point is in this display's top bar, including optional hover retention.
    public static func contains(_ point: CGPoint, inTopBandOf display: CGRect, height: CGFloat, padding: CGFloat = 0) -> Bool {
        display.contains(point) && point.y <= display.minY + height + padding
    }

    /// Whether the Visible control needs the Layout window's off-bar recovery path.
    public static func isStrandedVisibleControl(_ item: MenuBarItem, screens: [CGRect]) -> Bool {
        item.tag.matchesVisibleControlItem
            && barScreen(holding: item.bounds, among: screens) == nil
    }

    /// The screen, of screenFrames in CG-global points, whose menu bar holds
    /// frame, or nil when frame is on no bar.
    ///
    /// Rejects the x == -1 sentinel: macOS parks items there with isOnScreen
    /// still true and a Y on no screen or on the wrong display. The mid-line
    /// check is per screen so a bar on a display below the main one counts.
    public static func barScreen(holding frame: CGRect, among screenFrames: [CGRect]) -> CGRect? {
        guard frame.width > 0, frame.origin.x != transientSentinelX else { return nil }
        return screenFrames.first { screen in
            screen.contains(frame.origin) && frame.midY - screen.minY <= MenuBarItem.maxBarBandMidY
        }
    }

    /// Whether `frame` sits inside or spans macOS's native overflow control (`»`) on the same bar row.
    ///
    /// macOS 27.3 parks items folded behind the overflow control right-aligned to the control's
    /// trailing edge. Normal-width items span nearly the entire control; narrow items lie inside it.
    /// Both cover more than `minimumCoverage` of the narrower rectangle horizontally while
    /// intersecting vertically, and neither ends past the control, which a seated neighbor does.
    public static func isFoldedBehindNativeOverflow(
        _ frame: CGRect,
        overflowBounds: [CGRect],
        minimumCoverage: CGFloat = 0.5
    ) -> Bool {
        guard frame.width > 0, frame.height > 0 else { return false }
        return overflowBounds.contains { overflow in
            guard overflow.width > 0, overflow.height > 0, frame.maxX <= overflow.maxX + 1 else { return false }
            let overlap = frame.intersection(overflow)
            guard !overlap.isNull, overlap.width > 0, overlap.height > 0 else { return false }
            return overlap.width > min(frame.width, overflow.width) * minimumCoverage
        }
    }
}

public nonisolated extension MenuBarItem {
    /// Whether this item's AX frame is a phantom: a seat another on-band item
    /// already occupies.
    ///
    /// An evicted item can keep its last AX frame while something else is drawn
    /// there, and a drag aimed at it grabs the wrong item. Detected as a shared
    /// minX or large overlap; system clones and slivers are not peers.
    ///
    /// An item folded behind the native overflow control is a phantom on its own,
    /// since the control is drawn there, and it takes no seat from a peer.
    func hasPhantomFrame(among peers: [MenuBarItem]) -> Bool {
        guard !isSystemClone, bounds.width > 0, bounds.height > 0 else { return false }
        if isFoldedBehindNativeOverflow { return true }
        return peers.contains { peer in
            guard peer.windowID != windowID,
                  !peer.isSystemClone,
                  !peer.isFoldedBehindNativeOverflow,
                  peer.bounds.width >= MenuBarItemGeometry.phantomFramePeerMinimumWidth,
                  peer.bounds.height > 0,
                  abs(peer.bounds.midY - bounds.midY) <= MenuBarItemGeometry.maxDistanceFromBarMidY
            else {
                return false
            }
            if abs(peer.bounds.minX - bounds.minX) < MenuBarItemGeometry.phantomFrameXTolerance {
                return true
            }
            let overlap = bounds.intersection(peer.bounds).width
            return overlap >= MenuBarItemGeometry.phantomFrameMinimumOverlap &&
                overlap > min(bounds.width, peer.bounds.width) * MenuBarItemGeometry.phantomFrameOverlapFraction
        }
    }
}
