//
//  WorkshopLibrary.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel

/// The library's filter pills.
nonisolated enum WorkshopFilter: Hashable, CaseIterable {
    case all
    case visible
    case hidden
    case alwaysHidden

    init(_ section: MenuBarSectionName) {
        self = switch section {
        case .visible: .visible
        case .hidden: .hidden
        case .alwaysHidden: .alwaysHidden
        }
    }

    /// The section the filter keeps, or nil for every one.
    var section: MenuBarSectionName? {
        switch self {
        case .all: nil
        case .visible: .visible
        case .hidden: .hidden
        case .alwaysHidden: .alwaysHidden
        }
    }

    /// All, then a pill per section the bar has, so Always Hidden is offered only while it is on.
    static func offered(for sections: [MenuBarSectionName]) -> [Self] {
        [.all] + sections.map(Self.init)
    }
}

/// How the library orders its apps.
nonisolated enum WorkshopSort: Hashable {
    /// As Finder sorts names.
    case name
    /// As the bar runs, leading to trailing: Always Hidden, then Hidden, then Visible.
    case position
}

/// Every app on the bar or hidden from it, as a grid of icons under the stage.
enum WorkshopLibrary {
    nonisolated static let cell: CGFloat = 80
    nonisolated static let columnSpacing: CGFloat = 8
    nonisolated static let rowSpacing: CGFloat = 16
    static let icon: CGFloat = 40

    /// The apps filter and query keep, in sort's order. Sections are where the stage draws each app, which a move
    /// changes before the bar shows it, and barOrder is every app as the stage's bar runs.
    static func apps(
        in content: IconPaneContent,
        sections: [String: MenuBarSectionName],
        filter: WorkshopFilter,
        query: String,
        sort: WorkshopSort = .name,
        barOrder: [String] = []
    ) -> [IconPaneApp] {
        let kept = IconPaneFilter.apps(matching: query, in: content)
            .filter { app in filter.section.map { (sections[app.id] ?? app.section) == $0 } ?? true }
        let byName = kept.sorted { lhs, rhs in
            let order = lhs.name.localizedStandardCompare(rhs.name)
            return order == .orderedSame ? lhs.id < rhs.id : order == .orderedAscending
        }
        guard sort == .position else { return byName }
        let places = Dictionary(barOrder.enumerated().map { ($1, $0) }) { first, _ in first }
        // Stable, so an app the bar doesn't hold stays in name order after the rest.
        return byName.enumerated()
            .sorted { (places[$0.element.id] ?? Int.max, $0.offset) < (places[$1.element.id] ?? Int.max, $1.offset) }
            .map(\.element)
    }

    /// How many apps each pill would show with query typed, so a pill says what choosing it brings.
    static func counts(in content: IconPaneContent, sections: [String: MenuBarSectionName], query: String) -> [WorkshopFilter: Int] {
        let matching = IconPaneFilter.apps(matching: query, in: content)
        var counts: [WorkshopFilter: Int] = [.all: matching.count]
        for app in matching {
            counts[WorkshopFilter(sections[app.id] ?? app.section), default: 0] += 1
        }
        return counts
    }

    /// The sections a context menu offers for apps: each one at least one of them can go to.
    static func targets(for apps: [IconPaneApp]) -> [MenuBarSectionName] {
        MenuBarSectionName.allCases.filter { section in apps.contains { $0.canGo(to: section) } }
    }

    /// The columns of fixed cells that fit width, laid out from the leading edge.
    nonisolated static func columns(fitting width: CGFloat) -> Int {
        max(1, Int((width + columnSpacing) / (cell + columnSpacing)))
    }
}

/// The library's selection, kept as Finder keeps one: a click picks an app, Command adds or takes one away, and
/// Shift adds the run from the app last picked.
nonisolated struct WorkshopSelection: Equatable {
    enum Step {
        case left, right, up, down
    }

    private(set) var ids = Set<String>()
    /// Where a Shift-click or Shift-arrow runs from.
    private(set) var anchor: String?
    /// Where the arrows move from: the app last clicked or stepped to.
    private(set) var lead: String?

    var isEmpty: Bool {
        ids.isEmpty
    }

    func contains(_ id: String) -> Bool {
        ids.contains(id)
    }

    mutating func click(_ id: String, command: Bool, shift: Bool, in order: [String]) {
        if shift, let anchor, order.contains(anchor) {
            ids.formUnion(Self.run(from: anchor, to: id, in: order))
        } else if command {
            if ids.remove(id) == nil {
                ids.insert(id)
            }
            anchor = id
        } else {
            ids = [id]
            anchor = id
        }
        lead = id
    }

    /// An arrow: across a row, or a whole row up or down, stopping at the grid's edges.
    mutating func step(_ step: Step, columns: Int, extending: Bool, in order: [String]) {
        self.step(step, extending: extending, in: order) { lead, step in
            guard let index = order.firstIndex(of: lead) else { return nil }
            let next = index + (step == .up ? -1 : 1) * max(1, columns)
            return order.indices.contains(next) ? order[next] : nil
        }
    }

    /// An arrow over rows that hold different numbers of apps: Left and Right run along order, and Up and Down go
    /// where vertical says, stopping where it says nothing.
    mutating func step(_ step: Step, extending: Bool, in order: [String], vertical: (String, Step) -> String?) {
        guard let first = order.first else { return }
        let target: String
        if let lead, let index = order.firstIndex(of: lead) {
            let next = switch step {
            case .left: order.indices.contains(index - 1) ? order[index - 1] : nil
            case .right: order.indices.contains(index + 1) ? order[index + 1] : nil
            case .up, .down: vertical(lead, step)
            }
            target = next ?? lead
        } else {
            target = first
        }
        click(target, command: false, shift: extending, in: order)
    }

    /// Forgets apps that are gone.
    mutating func keep(only present: Set<String>) {
        ids.formIntersection(present)
        if let lead, !present.contains(lead) {
            self.lead = nil
        }
        if let anchor, !present.contains(anchor) {
            self.anchor = nil
        }
    }

    mutating func clear() {
        self = Self()
    }

    /// Command-A: every app shown, keeping the lead where it is when it is one of them.
    mutating func selectAll(_ order: [String]) {
        guard let first = order.first else { return }
        ids = Set(order)
        anchor = first
        if lead.map({ !order.contains($0) }) ?? true {
            lead = first
        }
    }

    /// What a context menu on app acts on: the whole selection when app is in it, else app alone, as in Finder.
    func subject(for app: IconPaneApp, in apps: [IconPaneApp]) -> [IconPaneApp] {
        ids.contains(app.id) ? chosen(in: apps) : [app]
    }

    /// The chosen apps, in apps' order.
    func chosen(in apps: [IconPaneApp]) -> [IconPaneApp] {
        apps.filter { ids.contains($0.id) }
    }

    /// What dragging app carries: the whole selection when app is in it, else app alone. Apps macOS keeps in place
    /// stay behind, and can't start a drag.
    func carried(by app: IconPaneApp, in apps: [IconPaneApp]) -> [IconPaneApp] {
        guard !app.isLocked else { return [] }
        return (ids.contains(app.id) ? chosen(in: apps) : [app]).filter { !$0.isLocked }
    }

    private static func run(from anchor: String, to id: String, in order: [String]) -> [String] {
        guard let from = order.firstIndex(of: anchor), let to = order.firstIndex(of: id) else { return [id] }
        return Array(order[min(from, to) ... max(from, to)])
    }
}
