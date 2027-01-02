//
//  ProfileStageBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// The display whose menu bar the stage draws, and that bar's height.
struct ProfileStageDisplay: Equatable {
    /// Below this, items' pictures would be cut off.
    static let shortestBar: CGFloat = 22

    let id: CGDirectDisplayID?
    let barHeight: CGFloat

    @MainActor static var current: Self {
        let screen = NSScreen.activeMenuBarScreenOrMain
        // Not the estimate, which logs on every read.
        let height = screen.map { $0.getMenuBarHeight() ?? $0.menuBarHeightFallback } ?? NSStatusBar.system.thickness
        return Self(id: screen?.displayID, barHeight: max(height, shortestBar))
    }
}

/// A profile's menu bar: each item at its real width, laid out from the trailing end as the real bar is.
nonisolated struct ProfileStageBar: Equatable {
    static let trailingInset: CGFloat = 8
    /// Room before the leading item, so it never sits against the stage's edge.
    static let leadingRoom: CGFloat = 32
    /// How much of the stage the bar fades over toward its leading edge, where an app's menus would be.
    static let fadeShare: CGFloat = 0.35
    /// So one item with a runaway width can't push every other one off the stage.
    static let widestItem: CGFloat = 320

    /// A section's items, left to right as the bar has them.
    struct Row: Equatable {
        let section: MenuBarSectionName
        let items: [Item]
    }

    struct Item: Equatable {
        let id: String
        let width: CGFloat
    }

    struct Entry: Equatable, Identifiable {
        let id: String
        let section: MenuBarSectionName
        let minX: CGFloat
        let width: CGFloat
    }

    let sections: [MenuBarSectionName]
    let stageWidth: CGFloat
    let contentWidth: CGFloat
    /// Left to right.
    let entries: [Entry]
    /// Where each section starts; an empty one starts where the next one does.
    private let starts: [MenuBarSectionName: CGFloat]

    init(rows: [Row], stageWidth: CGFloat) {
        let order: [MenuBarSectionName] = [.alwaysHidden, .hidden, .visible]
        let shown = order.compactMap { section in rows.first { $0.section == section } }
        let total = shown.flatMap(\.items).reduce(0) { $0 + $1.width }
        contentWidth = max(stageWidth, Self.leadingRoom + total + Self.trailingInset)
        var x = contentWidth - Self.trailingInset
        var entries = [Entry]()
        var starts = [MenuBarSectionName: CGFloat]()
        for row in shown.reversed() {
            for item in row.items.reversed() {
                x -= item.width
                entries.append(Entry(id: item.id, section: row.section, minX: x, width: item.width))
            }
            starts[row.section] = x
        }
        sections = shown.map(\.section)
        self.stageWidth = stageWidth
        self.entries = entries.reversed()
        self.starts = starts
    }

    /// How much of an item shows in section: all of it on the bar, less while it is hidden.
    static func veil(of section: MenuBarSectionName) -> Double {
        switch section {
        case .visible: 1
        case .hidden: 0.55
        case .alwaysHidden: 0.35
        }
    }

    /// Wider than the stage, the bar scrolls sideways from its trailing end.
    var scrolls: Bool {
        contentWidth > stageWidth
    }

    /// The stretch of bar a section takes, for the wash over a hidden one and the name under it.
    func span(of section: MenuBarSectionName) -> ClosedRange<CGFloat>? {
        guard let index = sections.firstIndex(of: section), let start = starts[section] else { return nil }
        let next = sections.indices.contains(index + 1) ? starts[sections[index + 1]] : nil
        return start ... max(start, next ?? contentWidth - Self.trailingInset)
    }

    /// How far in from the stage's leading edge the bar fades, kept clear of the leading item. None while it scrolls,
    /// where the leading items are the ones scrolled to.
    var fadeWidth: CGFloat {
        guard !scrolls, let first = sections.first.flatMap({ starts[$0] }) else { return 0 }
        return min(stageWidth * Self.fadeShare, max(0, first - Self.leadingRoom / 2))
    }
}
