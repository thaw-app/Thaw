//
//  DrawnItemFrame.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import ThawAXCore

/// Where MenuBarAgent actually draws an item, read from its own window.
///
/// On macOS 27 the Accessibility frame of a hidden item opened from the Thaw Bar can be a
/// phantom: a seat another item is drawn in. A real click aimed there opens the neighbour, and
/// a crop there shows a sliver of the item. MenuBarAgent's window has one child per drawn item,
/// owned by the item's app, so for an app with one item drawn it says where that item really is.
/// Its frames span the bar's full height, so only their x and width are used. The width is not the
/// Accessibility frame's: it has been seen both wider and narrower.
public nonisolated enum DrawnItemFrame {
    /// The frame the item is drawn at: x and width from its drawn entry, y and height from
    /// axFrame. Nil unless the read is settled and exactly one entry belongs to the item's app:
    /// its source process for an item MenuBarAgent hosts, whose own entries are other items.
    public static func drawnFrame(
        for axFrame: CGRect,
        ownerPID: pid_t,
        sourcePID: pid_t?,
        in entries: [MenuBarAgentWindow.Entry]?,
        displays: [CGRect] = []
    ) -> CGRect? {
        guard let drawn = drawnEntry(for: axFrame, ownerPID: ownerPID, sourcePID: sourcePID, in: entries, displays: displays) else {
            return nil
        }
        return CGRect(x: drawn.frame.minX, y: axFrame.minY, width: drawn.frame.width, height: axFrame.height)
    }

    private static func drawnEntry(
        for axFrame: CGRect,
        ownerPID: pid_t,
        sourcePID: pid_t?,
        in entries: [MenuBarAgentWindow.Entry]?,
        displays: [CGRect] = []
    ) -> MenuBarAgentWindow.Entry? {
        guard let entries = entries.flatMap(MenuBarAgentWindow.settled),
              let app = processes(ownerPID: ownerPID, sourcePID: sourcePID).first
        else { return nil }
        let own = onDisplay(of: axFrame, entries, displays: displays).filter { $0.ownerPID == app }
        return own.count == 1 ? own.first : nil
    }

    /// Whether axFrame sits on an item another app has drawn: a shared left edge or a large
    /// overlap, as MenuBarItem.hasPhantomFrame(among:) decides between items.
    public static func isPhantom(
        _ axFrame: CGRect,
        ownerPID: pid_t,
        sourcePID: pid_t?,
        in entries: [MenuBarAgentWindow.Entry]?,
        displays: [CGRect] = []
    ) -> Bool {
        guard axFrame.width > 0, let entries = entries.flatMap(MenuBarAgentWindow.settled) else { return false }
        let own = Set(processes(ownerPID: ownerPID, sourcePID: sourcePID))
        return onDisplay(of: axFrame, entries, displays: displays).contains { entry in
            guard !own.contains(entry.ownerPID),
                  entry.frame.width >= MenuBarItemGeometry.phantomFramePeerMinimumWidth
            else { return false }
            if abs(entry.frame.minX - axFrame.minX) < MenuBarItemGeometry.phantomFrameXTolerance {
                return true
            }
            let overlap = min(axFrame.maxX, entry.frame.maxX) - max(axFrame.minX, entry.frame.minX)
            return overlap >= MenuBarItemGeometry.phantomFrameMinimumOverlap
                && overlap > min(axFrame.width, entry.frame.width) * MenuBarItemGeometry.phantomFrameOverlapFraction
        }
    }

    /// Where a real click should land: its drawn frame, else axFrame unless phantom/folded or
    /// `requireDrawnVerification` demands positive settled drawn confirmation of an unfolded seat.
    /// When `destinationDisplay` names a different display than `axFrame`, aims directly at the
    /// unique unfolded drawn seat on `destinationDisplay` so cross-display clicks onto an expanded
    /// overflow bar do not suffer mirrored-offset drift or collapsed-lane clipping.
    public static func clickFrame(
        for axFrame: CGRect,
        ownerPID: pid_t,
        sourcePID: pid_t?,
        in entries: [MenuBarAgentWindow.Entry]?,
        displays: [CGRect] = [],
        destinationDisplay: CGRect? = nil,
        isMultiItemOwner: Bool = false,
        isTransientIndicator: Bool = false,
        requireDrawnVerification: Bool = false
    ) -> CGRect? {
        let read: MenuBarAgentWindow.SettledRead = entries.flatMap(MenuBarAgentWindow.settled).map { .settled($0) } ?? .unavailable
        return clickFrame(
            for: axFrame,
            ownerPID: ownerPID,
            sourcePID: sourcePID,
            in: read,
            displays: displays,
            destinationDisplay: destinationDisplay,
            isMultiItemOwner: isMultiItemOwner,
            isTransientIndicator: isTransientIndicator,
            requireDrawnVerification: requireDrawnVerification
        )
    }

    /// Settled-read variant of `clickFrame` that fails closed when per-Space windows on the target
    /// display disagree on drawn layout.
    public static func clickFrame(
        for axFrame: CGRect,
        ownerPID: pid_t,
        sourcePID: pid_t?,
        in read: MenuBarAgentWindow.SettledRead,
        displays: [CGRect] = [],
        destinationDisplay: CGRect? = nil,
        isMultiItemOwner: Bool = false,
        isTransientIndicator: Bool = false,
        requireDrawnVerification: Bool = false
    ) -> CGRect? {
        let entries: [MenuBarAgentWindow.Entry]?
        switch read {
        case let .settled(settledEntries):
            entries = settledEntries
        case .disagreed:
            return nil
        case .unavailable:
            entries = nil
        }
        if let destinationDisplay,
           displays.first(where: { $0.contains(CGPoint(x: axFrame.midX, y: axFrame.midY)) }) != destinationDisplay
        {
            return crossDisplayClickFrame(
                for: axFrame,
                ownerPID: ownerPID,
                sourcePID: sourcePID,
                in: entries,
                on: destinationDisplay,
                displays: displays,
                isMultiItemOwner: isMultiItemOwner,
                isTransientIndicator: isTransientIndicator,
                requireDrawnVerification: requireDrawnVerification
            )
        }
        let displayEntries = entries.map { onDisplay(of: axFrame, $0, displays: displays) } ?? []
        if !isMultiItemOwner,
           let entry = drawnEntry(for: axFrame, ownerPID: ownerPID, sourcePID: sourcePID, in: entries, displays: displays)
        {
            let drawn = CGRect(x: entry.frame.minX, y: axFrame.minY, width: entry.frame.width, height: axFrame.height)
            guard !isHiddenByOverflow(
                frame: drawn,
                isTransient: isTransientIndicator || entry.isTransientIndicator,
                in: displayEntries
            ) else {
                return nil
            }
            return drawn
        }
        guard !requireDrawnVerification else { return nil }
        guard !isHiddenByOverflow(frame: axFrame, isTransient: isTransientIndicator, in: displayEntries) else {
            return nil
        }
        return isPhantom(axFrame, ownerPID: ownerPID, sourcePID: sourcePID, in: entries, displays: displays) ? nil : axFrame
    }

    private static func crossDisplayClickFrame(
        for axFrame: CGRect,
        ownerPID: pid_t,
        sourcePID: pid_t?,
        in entries: [MenuBarAgentWindow.Entry]?,
        on destination: CGRect,
        displays: [CGRect],
        isMultiItemOwner: Bool,
        isTransientIndicator: Bool,
        requireDrawnVerification: Bool
    ) -> CGRect? {
        guard let settled = entries,
              let app = processes(ownerPID: ownerPID, sourcePID: sourcePID).first
        else {
            return requireDrawnVerification ? nil : axFrame
        }
        let onDestination = settled.filter { destination.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
        guard !onDestination.isEmpty else {
            return nil
        }
        let own = onDestination.filter { !$0.isOverflowIndicator && $0.ownerPID == app }
        if !isMultiItemOwner, own.count == 1, let drawn = own.first {
            guard !isHiddenByOverflow(
                frame: drawn.frame,
                isTransient: isTransientIndicator || drawn.isTransientIndicator,
                in: onDestination
            ) else {
                return nil
            }
            return drawn.frame
        }
        if own.isEmpty {
            return nil
        }
        guard !requireDrawnVerification else { return nil }
        let mirrored = MirroredBarGeometry.frame(axFrame, on: destination, displayBounds: displays)
        guard !isHiddenByOverflow(frame: mirrored, isTransient: isTransientIndicator, in: onDestination),
              !isPhantom(mirrored, ownerPID: ownerPID, sourcePID: sourcePID, in: onDestination, displays: displays)
        else {
            return nil
        }
        return axFrame
    }

    /// Whether `frame` is folded onto an overflow control or sits in a slot hidden alongside it
    /// (regular items left of a collapsed chevron, or transient pills left of an expanded chevron).
    private static func isHiddenByOverflow(
        frame: CGRect,
        isTransient: Bool,
        in displayEntries: [MenuBarAgentWindow.Entry]
    ) -> Bool {
        let overflowBounds = MenuBarAgentWindow.overflowIndicatorFrames(in: displayEntries)
        if MenuBarItemGeometry.isFoldedBehindNativeOverflow(frame, overflowBounds: overflowBounds) {
            return true
        }
        let controls = displayEntries.filter { $0.isOverflowIndicator && !$0.frame.isEmpty }
        return controls.contains { control in
            frame.minX < control.frame.minX && isTransient == control.isExpandedOverflowIndicator
        }
    }

    /// How far apart, in points, the centres of an item's drawn and Accessibility frames may be before its
    /// picture is cut at the drawn one. Six items at rest on one Mac (macOS 27.3, no notch) were 0.5 to 0.8 apart.
    public static let cropAgreementTolerance: CGFloat = 2

    /// Where a picture of the item is cut: axFrame, moved sideways onto the centre of its drawn frame when
    /// that is known and more than cropAgreementTolerance away. The size stays axFrame's, like every other picture.
    public static func cropFrame(
        for axFrame: CGRect,
        ownerPID: pid_t,
        sourcePID: pid_t?,
        in entries: [MenuBarAgentWindow.Entry]?
    ) -> CGRect {
        guard let drawn = drawnFrame(for: axFrame, ownerPID: ownerPID, sourcePID: sourcePID, in: entries) else {
            return axFrame
        }
        let shift = drawn.midX - axFrame.midX
        return abs(shift) > cropAgreementTolerance ? axFrame.offsetBy(dx: shift, dy: 0) : axFrame
    }

    /// Whether a picture cut at frame would take in another app's drawn item. A moved crop keeps the
    /// reported width, which can be wider than the seat the item is drawn in.
    public static func takesInNeighbour(
        _ frame: CGRect,
        ownerPID: pid_t,
        sourcePID: pid_t?,
        in entries: [MenuBarAgentWindow.Entry]?
    ) -> Bool {
        guard let entries = entries.flatMap(MenuBarAgentWindow.settled) else { return false }
        let own = Set(processes(ownerPID: ownerPID, sourcePID: sourcePID))
        return entries.contains { entry in
            !own.contains(entry.ownerPID)
                && entry.frame.width >= MenuBarItemGeometry.phantomFramePeerMinimumWidth
                && min(frame.maxX, entry.frame.maxX) - max(frame.minX, entry.frame.minX) >= MenuBarItemGeometry.phantomFrameMinimumOverlap
        }
    }

    /// The process whose drawn entries are the item's: its source for an item MenuBarAgent hosts.
    public static func appPID(ownerPID: pid_t, sourcePID: pid_t?) -> pid_t? {
        processes(ownerPID: ownerPID, sourcePID: sourcePID).first
    }

    /// The entries on the display holding axFrame, or all when none holds it: MenuBarAgent's first
    /// window can be another display's bar.
    private static func onDisplay(
        of axFrame: CGRect,
        _ entries: [MenuBarAgentWindow.Entry],
        displays: [CGRect]
    ) -> [MenuBarAgentWindow.Entry] {
        guard let display = displays.first(where: { $0.contains(CGPoint(x: axFrame.midX, y: axFrame.midY)) }) else {
            return entries
        }
        return entries.filter { display.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
    }

    /// The item's known processes, the source first, without repeats.
    private static func processes(ownerPID: pid_t, sourcePID: pid_t?) -> [pid_t] {
        var pids: [pid_t] = []
        for pid in [sourcePID, ownerPID].compactMap(\.self) where pid > 0 && !pids.contains(pid) {
            pids.append(pid)
        }
        return pids
    }
}
