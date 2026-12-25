//
//  LeadingBarPlacement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation

/// Where the bar goes on one display and what it shows there. Frames are in Core Graphics screen coordinates.
nonisolated struct LeadingBarPlacement: Equatable {
    var fit: LeadingBarFit
    var profiles: [ProfileMetadata]
    var activeProfileID: UUID?
    var shortcuts: [CustomItemAction]
    var frame: CGRect

    /// Nil when there is no room, or nothing to show. itemFrames are the menu bar items on any display.
    @MainActor
    static func find(
        room: ThawBarMenuBarRoom,
        display: CGRect,
        itemFrames: [CGRect],
        contents: LeadingBarContents,
        profiles: [ProfileMetadata],
        activeProfileID: UUID?
    ) -> Self? {
        let menus = room.coveredMenus
        let firstItem = itemFrames.filter { $0.intersects(display) && $0.maxX > menus.maxX }.map(\.minX).min()
        let end = min(room.slot.upperBound, firstItem ?? .infinity)
        let profiles = contents.showsProfiles ? profiles : []
        let shortcuts = contents.runnableShortcuts
        guard let fit = LeadingBarFit.best(
            room: end - menus.maxX,
            nameWidths: profiles.map { LeadingBarView.nameWidth($0.name) },
            menuWidth: LeadingBarView.menuWidth(activeName: profiles.first { $0.id == activeProfileID }?.name),
            shortcutCount: shortcuts.count
        ) else { return nil }
        return Self(
            fit: fit,
            profiles: profiles,
            activeProfileID: activeProfileID,
            shortcuts: shortcuts,
            frame: CGRect(x: menus.maxX, y: menus.minY, width: fit.width, height: menus.height)
        )
    }
}
