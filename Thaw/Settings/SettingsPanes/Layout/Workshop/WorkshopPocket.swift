//
//  WorkshopPocket.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

/// The Pocket: each app in one place. The Visible apps are on the bar, and each hidden section's apps are in the tray
/// under it, or a list under the stage, in menu bar order, the order they come out in when the section is shown.
enum WorkshopPocket {
    /// How long a drag rests on the folded Always Hidden row before the row opens.
    nonisolated static let springDelay = Duration.milliseconds(600)

    /// An app's row in a list, where the view laid it out.
    nonisolated struct Cell: Equatable {
        let id: String
        let frame: CGRect
    }

    /// A hidden section's apps: the section's row as the stage draws it, kept to the apps the search finds.
    static func apps(in section: MenuBarSectionName, rows: [WorkshopRow], content: IconPaneContent, query: String) -> [IconPaneApp] {
        let found = Dictionary(IconPaneFilter.apps(matching: query, in: content).map { ($0.id, $0) }) { first, _ in first }
        return rows.first { $0.section == section }?.ids.compactMap { found[$0] } ?? []
    }

    /// The list under point and where a drop there lands, or nil outside every list.
    nonisolated static func slot(
        at point: CGPoint,
        areas: [MenuBarSectionName: CGRect],
        cells: (MenuBarSectionName) -> [Cell],
        carried: Set<String>
    ) -> WorkshopBar.Slot? {
        guard let section = areas.first(where: { $0.value.contains(point) })?.key else { return nil }
        return WorkshopBar.Slot(section: section, before: before(at: point, cells: cells(section), carried: carried))
    }

    /// The app a drop at point goes before in a list: the one it is on, or the next one on that row's lower half, so
    /// the drop lands where it was let go, and anywhere else in the list at the end. A carried app keeps its place, so
    /// a drop on it goes back where it was.
    nonisolated static func before(at point: CGPoint, cells: [Cell], carried: Set<String>) -> String? {
        guard let index = cells.firstIndex(where: { $0.frame.contains(point) }) else { return nil }
        let cell = cells[index]
        let from = carried.contains(cell.id) || point.y >= cell.frame.midY ? index + 1 : index
        return cells[from...].first { !carried.contains($0.id) }?.id
    }
}

/// Always Hidden's fold in the Pocket: folded until the person or a drag opens it, and open while a search finds apps
/// in it, unless the person folds it under that search.
nonisolated struct WorkshopFold: Equatable {
    private(set) var isUnfolded = false
    /// The search it was folded under, which keeps it folded until the search changes.
    private var foldedUnder: String?

    /// Whether Always Hidden shows its apps, with query typed and finds of its apps matching it.
    func isOpen(query: String, finds: Int) -> Bool {
        isUnfolded || (!query.isEmpty && finds > 0 && query != foldedUnder)
    }

    mutating func toggle(query: String, finds: Int) {
        if isOpen(query: query, finds: finds) {
            isUnfolded = false
            foldedUnder = query.isEmpty ? nil : query
        } else {
            open()
        }
    }

    mutating func open() {
        isUnfolded = true
        foldedUnder = nil
    }
}
