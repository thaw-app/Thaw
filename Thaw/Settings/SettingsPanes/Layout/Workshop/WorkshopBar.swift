//
//  WorkshopBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// How much of the bar the stage shows, as a click on Thaw's icon in it decides. Each case shows more than the last.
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

    /// What a click on the icon shows next.
    func after(_ intent: ControlItem.PrimaryActionIntent) -> Self {
        switch intent {
        case .toggleSection: self == .collapsed ? .hidden : .collapsed
        case .toggleAlwaysHidden: self == .alwaysHidden ? .collapsed : .alwaysHidden
        case .showAlwaysHidden: .alwaysHidden
        case .contextMenu, .none: self
        }
    }

    /// A click's meaning, read as the real icon reads one: Option is for Always Hidden while that section is on.
    static func intent(modifierFlags: NSEvent.ModifierFlags, alwaysHiddenEnabled: Bool) -> ControlItem.PrimaryActionIntent {
        ControlItem.menuBarAgentPrimaryActionIntent(
            identifier: .visible,
            modifierFlags: modifierFlags,
            clickCount: 1,
            usesDoubleClick: false,
            usesOptionClick: alwaysHiddenEnabled
        )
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
    /// An empty hidden section's run: a handle's width, so the handles on either side of it never overlap and the
    /// run between them still takes a drop.
    static let emptyRun: CGFloat = 24
    /// How much of an app a search leaves showing while it finds others and not it.
    static let unfound = 0.35

    struct Entry: Equatable, Identifiable {
        let id: String
        let section: MenuBarSectionName
        let minX: CGFloat
        let width: CGFloat

        var midX: CGFloat {
            minX + width / 2
        }
    }

    /// Where a drop lands: in section, just before an app, or at the section's end without one.
    struct Slot: Equatable {
        let section: MenuBarSectionName
        let before: String?
    }

    /// The room the bar makes for a carried app.
    struct Gap: Equatable {
        let slot: Slot
        let width: CGFloat
    }

    /// Where one shown section meets the next, which a handle drags.
    struct Boundary: Equatable, Identifiable {
        let left: MenuBarSectionName
        let right: MenuBarSectionName
        let x: CGFloat

        var id: MenuBarSectionName {
            right
        }
    }

    let sections: [MenuBarSectionName]
    let stageWidth: CGFloat
    let contentWidth: CGFloat
    /// Left to right. A carried app keeps its place with no width, so its view and its gesture stay.
    let entries: [Entry]
    let gapMinX: CGFloat?
    /// Where each shown section starts; an empty one starts where the next one does.
    private let starts: [MenuBarSectionName: CGFloat]
    private let carried: Set<String>

    init(
        rows: [WorkshopRow],
        widths: [String: CGFloat],
        reveal: WorkshopReveal,
        stageWidth: CGFloat,
        carried: Set<String> = [],
        gap: Gap? = nil
    ) {
        let shown = reveal.sections.compactMap { section in rows.first { $0.section == section } }
        let sequence = shown.flatMap { row in Self.elements(of: row, widths: widths, carried: carried, gap: gap) }
        let total = sequence.reduce(0) { $0 + $1.width }
        contentWidth = max(stageWidth, Self.leadingRoom + total + Self.trailingInset)
        var x = contentWidth - Self.trailingInset
        var entries = [Entry]()
        var starts = [MenuBarSectionName: CGFloat]()
        var gapMinX: CGFloat?
        for section in shown.map(\.section).reversed() {
            for element in sequence.reversed() where element.section == section {
                x -= element.width
                switch element.kind {
                case let .app(id): entries.append(Entry(id: id, section: section, minX: x, width: element.width))
                case .gap: gapMinX = x
                case .room: break
                }
            }
            starts[section] = x
        }
        sections = shown.map(\.section)
        self.stageWidth = stageWidth
        self.entries = entries.reversed()
        self.gapMinX = gapMinX
        self.starts = starts
        self.carried = carried
    }

    /// A row's apps at their widths, a carried one at none, with the gap where the drag would land, and room in a
    /// hidden section that would otherwise take none.
    private static func elements(of row: WorkshopRow, widths: [String: CGFloat], carried: Set<String>, gap: Gap?) -> [WorkshopBarElement] {
        var elements = row.ids.map { id in
            WorkshopBarElement(kind: .app(id), section: row.section, width: carried.contains(id) ? 0 : widths[id] ?? fallbackWidth)
        }
        if let gap, gap.slot.section == row.section {
            let index = gap.slot.before.flatMap { before in row.ids.firstIndex(of: before) } ?? elements.endIndex
            elements.insert(WorkshopBarElement(kind: .gap, section: row.section, width: gap.width), at: index)
        }
        if row.section != .visible, elements.allSatisfy({ $0.width == 0 }) {
            elements.append(WorkshopBarElement(kind: .room, section: row.section, width: emptyRun))
        }
        return elements
    }

    /// The app drawn under x, if any.
    func entry(at x: CGFloat) -> Entry? {
        entries.first { $0.width > 0 && $0.minX <= x && x < $0.minX + $0.width }
    }

    /// An app's width on the bar: its items side by side, as the bar draws them.
    static func width(of items: [MenuBarItem]) -> CGFloat {
        items.reduce(0) { total, item in
            total + (item.bounds.width > 0 ? min(item.bounds.width, widestItem) : fallbackWidth)
        }
    }

    /// How much of an app shows in section: all of it on the bar, less while it is hidden.
    static func veil(of section: MenuBarSectionName) -> Double {
        switch section {
        case .visible: 1
        case .hidden: 0.55
        case .alwaysHidden: 0.35
        }
    }

    /// How much of an app's picture shows, on the bar or in the Pocket's tray: none while it is carried, veil while
    /// its section is veiled, and less while a search finds other apps and not it, so nothing moves for a search.
    static func opacity(width: CGFloat, veil: Double = 1, isFound: Bool?) -> Double {
        guard width > 0 else { return 0 }
        return isFound == false ? veil * unfound : veil
    }

    /// Wider than the stage, the bar scrolls sideways from its trailing end.
    var scrolls: Bool {
        contentWidth > stageWidth
    }

    var maxOffset: CGFloat {
        max(0, contentWidth - stageWidth)
    }

    /// The scroll offset distance from the trailing end comes to. The bar keeps its trailing end in place as it
    /// grows or shrinks, so this is where it will be after a reveal.
    func offset(fromTrailing distance: CGFloat) -> CGFloat {
        min(max(0, maxOffset - distance), maxOffset)
    }

    /// The scroll offset that brings id's app into view with room beside it, or nil when it is in view at offset
    /// already, as far in as the bar goes, or isn't drawn.
    func offset(bringing id: String, intoViewFrom offset: CGFloat) -> CGFloat? {
        guard scrolls, let entry = entries.first(where: { $0.id == id && $0.width > 0 }) else { return nil }
        let room = Self.leadingRoom
        let target = if entry.minX < offset + room {
            max(0, entry.minX - room)
        } else if entry.minX + entry.width > offset + stageWidth - room {
            min(maxOffset, entry.minX + entry.width + room - stageWidth)
        } else {
            offset
        }
        return target == offset ? nil : target
    }

    var boundaries: [Boundary] {
        zip(sections, sections.dropFirst()).compactMap { left, right in
            starts[right].map { Boundary(left: left, right: right, x: $0) }
        }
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

    /// The slot under x: the section whose span holds it, before the first app there past x. Left of every section is
    /// the first one, so an empty Hidden still takes a drop left of the handle.
    func slot(at x: CGFloat) -> Slot? {
        guard let section = sections.last(where: { (starts[$0] ?? .infinity) <= x }) ?? sections.first else { return nil }
        let before = entries.first { $0.section == section && !carried.contains($0.id) && $0.midX > x }
        return Slot(section: section, before: before?.id)
    }

    /// The slot an app sits in, so a drop back there can be told apart from a move.
    static func slot(of id: String, in rows: [WorkshopRow], carried: Set<String>) -> Slot? {
        guard let row = rows.first(where: { $0.ids.contains(id) }), let index = row.ids.firstIndex(of: id) else { return nil }
        return Slot(section: row.section, before: row.ids[(index + 1)...].first { !carried.contains($0) })
    }
}

/// What takes room on the bar, left to right in one section.
private nonisolated struct WorkshopBarElement {
    enum Kind {
        case app(String)
        case gap
        /// An empty hidden section's room.
        case room
    }

    let kind: Kind
    let section: MenuBarSectionName
    let width: CGFloat
}
