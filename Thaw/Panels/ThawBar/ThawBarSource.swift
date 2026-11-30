//
//  ThawBarSource.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

nonisolated struct ThawBarEntry: Identifiable, Equatable, Sendable {
    let item: MenuBarItem

    var id: String {
        item.uniqueIdentifier
    }
}

/// What the Thaw Bar shows and what its items do, supplied by the app that hosts the bar.
@MainActor
protocol ThawBarSource: AnyObject {
    /// Read while the bar draws, so observable state read here redraws the bar when it changes.
    func entries(on display: CGDirectDisplayID) -> [ThawBarEntry]

    /// Hidden and Always Hidden show their own message when empty, so only another empty section reads this:
    /// until true, it shows a loading row, then a failure row once loading times out.
    var hasFoundItems: Bool { get }

    /// Read while the bar draws, like entries(on:). Nil draws an empty tile.
    func picture(for entry: ThawBarEntry) -> MenuBarItemDisplayImage?

    /// While false, a bar with entries shows a loading row, then a failure row once loading times out.
    var canShowPictures: Bool { get }

    /// Called once the bar has closed; returns whether the entry opened.
    func open(_ entry: ThawBarEntry, with button: CGMouseButton, on display: CGDirectDisplayID) async -> Bool

    /// Nil leaves Option-right-click to the item's app.
    func menu(for entry: ThawBarEntry) -> NSMenu?
}
