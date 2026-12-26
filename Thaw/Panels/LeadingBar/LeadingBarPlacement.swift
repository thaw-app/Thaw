//
//  LeadingBarPlacement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// The free stretch of one display's menu bar after the front app's menus, in Core Graphics screen coordinates.
nonisolated struct LeadingBarPlacement: Equatable {
    /// Empty when the items start right after the menus.
    var room: CGRect

    /// itemFrames are the menu bar items on any display.
    init(room: ThawBarMenuBarRoom, display: CGRect, itemFrames: [CGRect]) {
        let menus = room.coveredMenus
        let firstItem = itemFrames.filter { $0.intersects(display) && $0.maxX > menus.maxX }.map(\.minX).min()
        let end = min(room.slot.upperBound, firstItem ?? .infinity)
        self.room = CGRect(x: menus.maxX, y: menus.minY, width: max(end - menus.maxX, 0), height: menus.height)
    }

    /// Where a bar of this width goes, against the menus.
    func frame(width: CGFloat) -> CGRect {
        CGRect(x: room.minX, y: room.minY, width: width, height: room.height)
    }
}
