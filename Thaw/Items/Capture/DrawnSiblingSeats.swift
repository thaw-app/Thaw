//
//  DrawnSiblingSeats.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import ThawAXCore
import ThawAXProvider

/// An app can go on listing its items at seats they had before the bar was rebuilt.
/// MenuBarAgent's window says where they are but not which is which, so the two are paired off in order.
nonisolated extension LiveMenuBarCaptureReader {
    /// The count and the order pair the items; the width only guards against a list from another layout.
    static let siblingWidthTolerance: CGFloat = 12

    static func isOffItsDrawnSiblings(_ frame: CGRect, app: pid_t?, in entries: [MenuBarAgentWindow.Entry]) -> Bool {
        let own = drawnFrames(of: app, in: entries)
        guard own.count > 1 else { return false }
        return !own.contains { abs($0.midX - frame.midX) <= DrawnItemFrame.cropAgreementTolerance }
    }

    /// Nil unless as many are drawn as listed, in like widths: no picture beats a neighbor's.
    static func siblingSeat(
        for frame: CGRect,
        app: pid_t?,
        in entries: [MenuBarAgentWindow.Entry],
        catalog: [AXGeometryCatalog.Entry]
    ) -> CGRect? {
        guard let app else { return nil }
        let drawn = drawnFrames(of: app, in: entries)
        // An item lists its root and its children under one index; the widest is the item.
        let listed = Dictionary(grouping: catalog.filter { $0.ownerPID == app && $0.frame.width > 0 }, by: \.itemIndex)
            .values
            .compactMap { $0.map(\.frame).max { $0.width < $1.width } }
            .sorted { $0.minX < $1.minX }
        guard drawn.count > 1, drawn.count == listed.count,
              zip(drawn, listed).allSatisfy({ abs($0.width - $1.width) <= siblingWidthTolerance }),
              let index = listed.firstIndex(where: { AXCropRules.hasStableCaptureBounds(before: $0, after: frame) })
        else { return nil }
        let seat = drawn[index]
        if seat.width - frame.width > DrawnItemFrame.cropAgreementTolerance {
            return CGRect(x: seat.minX, y: frame.minY, width: seat.width, height: frame.height)
        }
        let shift = seat.midX - frame.midX
        return abs(shift) > DrawnItemFrame.cropAgreementTolerance ? frame.offsetBy(dx: shift, dy: 0) : frame
    }

    private static func drawnFrames(of app: pid_t?, in entries: [MenuBarAgentWindow.Entry]) -> [CGRect] {
        guard let app else { return [] }
        return entries.filter { $0.ownerPID == app && !$0.isOverflowIndicator && $0.frame.width > 0 }
            .map(\.frame)
            .sorted { $0.minX < $1.minX }
    }
}
