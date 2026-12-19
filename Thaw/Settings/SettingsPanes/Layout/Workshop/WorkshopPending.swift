//
//  WorkshopPending.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// A section's apps as the workshop draws them.
nonisolated struct WorkshopRow: Equatable {
    let section: MenuBarSectionName
    /// The row's apps, left to right as the bar has them.
    let ids: [String]
}

/// A drop the bar hasn't shown yet: the workshop draws the app where it was dropped until the content catches up.
nonisolated struct WorkshopPending: Equatable {
    /// The longest a landed drop is drawn by hand, in case the content never shows a change.
    static let patience = Duration.seconds(2)

    let app: String
    let section: MenuBarSectionName
    /// The app it went before, or nil for the row's end.
    let before: String?

    /// The rows for sections, from content, with each pending drop drawn where it went.
    static func rows(_ sections: [MenuBarSectionName], content: IconPaneContent, pending: [WorkshopPending]) -> [WorkshopRow] {
        sections.map { section in
            var ids = content.apps(in: section).map(\.id)
            for drop in pending {
                ids.removeAll { $0 == drop.app }
                guard drop.section == section else { continue }
                let index = drop.before.flatMap { ids.firstIndex(of: $0) } ?? ids.endIndex
                ids.insert(drop.app, at: index)
            }
            return WorkshopRow(section: section, ids: ids)
        }
    }

    /// Whether content read after a landed move shows it: something changed, and the app is in its new section,
    /// or gone from the bar.
    func isShown(in content: IconPaneContent, after previous: IconPaneContent) -> Bool {
        content != previous && (content.apps.first { $0.id == app }?.section ?? section) == section
    }
}
