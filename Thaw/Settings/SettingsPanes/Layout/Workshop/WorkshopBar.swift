//
//  WorkshopBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// How much of the bar the stage shows. Each case shows more than the last.
nonisolated enum WorkshopReveal: Hashable, Comparable {
    /// Only the Visible apps, as the bar rests.
    case collapsed
    /// Hidden's apps too, on the leading side of the Visible ones.
    case hidden
    /// Always Hidden's apps as well, further out.
    case alwaysHidden

    /// The sections drawn, left to right.
    var sections: [MenuBarSectionName] {
        switch self {
        case .collapsed: [.visible]
        case .hidden: [.hidden, .visible]
        case .alwaysHidden: [.alwaysHidden, .hidden, .visible]
        }
    }

    /// The least that draws every one of sections.
    static func showing(_ sections: Set<MenuBarSectionName>) -> Self {
        if sections.contains(.alwaysHidden) {
            .alwaysHidden
        } else if sections.contains(.hidden) {
            .hidden
        } else {
            .collapsed
        }
    }
}

/// The stage's menu bar: each shown app at its real width, laid out from the trailing end as the real bar is.
nonisolated struct WorkshopBar: Equatable {
    static let trailingInset: CGFloat = 8
    /// Room before the leading app, so it never sits against the stage's edge.
    static let leadingRoom: CGFloat = 32
    /// How much of the stage the bar fades over toward its leading edge, where an app's menus would be.
    static let fadeShare: CGFloat = 0.35
    /// For an item that reports no width.
    static let fallbackWidth: CGFloat = 24
    /// So one item with a runaway width can't push every other one off the stage.
    static let widestItem: CGFloat = 320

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
    /// Where each shown section starts.
    private let starts: [MenuBarSectionName: CGFloat]

    init(rows: [WorkshopRow], widths: [String: CGFloat], reveal: WorkshopReveal, stageWidth: CGFloat) {
        let shown = reveal.sections.compactMap { section in rows.first { $0.section == section } }
        let width = { (id: String) in widths[id] ?? Self.fallbackWidth }
        let total = shown.flatMap(\.ids).reduce(0) { $0 + width($1) }
        contentWidth = max(stageWidth, Self.leadingRoom + total + Self.trailingInset)
        var x = contentWidth - Self.trailingInset
        var entries = [Entry]()
        var starts = [MenuBarSectionName: CGFloat]()
        for row in shown.reversed() {
            for id in row.ids.reversed() {
                x -= width(id)
                entries.append(Entry(id: id, section: row.section, minX: x, width: width(id)))
            }
            starts[row.section] = x
        }
        sections = shown.map(\.section)
        self.stageWidth = stageWidth
        self.entries = entries.reversed()
        self.starts = starts
    }

    /// How much of an app shows in section: all of it on the bar, less while it is hidden.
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

    /// The stretch of bar a section takes, for the veil over a hidden one.
    func span(of section: MenuBarSectionName) -> ClosedRange<CGFloat>? {
        guard let index = sections.firstIndex(of: section), let start = starts[section] else { return nil }
        let next = sections.indices.contains(index + 1) ? starts[sections[index + 1]] : nil
        return start ... max(start, next ?? contentWidth - Self.trailingInset)
    }

    /// How far in from the stage's leading edge the bar fades, kept clear of the leading app. None while it scrolls,
    /// where the leading apps are the ones scrolled to.
    var fadeWidth: CGFloat {
        guard !scrolls, let first = sections.first.flatMap({ starts[$0] }) else { return 0 }
        return min(stageWidth * Self.fadeShare, max(0, first - Self.leadingRoom / 2))
    }
}
