//
//  WorkshopStrip.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// What the strip between the stage and the library says about the selection.
nonisolated enum WorkshopStrip: Equatable {
    /// How many apps a section has.
    struct Count: Equatable {
        let section: MenuBarSectionName
        let count: Int
    }

    /// Nothing chosen: how many apps each section has, in the pane's order.
    case summary([Count])
    /// One app, with where it shows.
    case one(IconPaneApp, WorkshopChoice)
    /// One app macOS keeps in place, with why.
    case locked(IconPaneApp, reason: String)
    /// Several apps, with one choice for them all.
    case several(Int, WorkshopChoice)

    /// Sections are where the stage draws each app, which a move changes before the bar shows it.
    init(chosen: [IconPaneApp], content: IconPaneContent, shown: [String: MenuBarSectionName]) {
        let choice = WorkshopChoice(apps: chosen, sections: content.sections, shown: shown)
        if chosen.isEmpty {
            self = .summary(content.sections.map { section in
                Count(section: section, count: content.apps.count { (shown[$0.id] ?? $0.section) == section })
            })
        } else if let app = chosen.first, chosen.count == 1 {
            self = app.lockReason.map { .locked(app, reason: $0) } ?? .one(app, choice)
        } else {
            self = .several(chosen.count, choice)
        }
    }

    /// The choice Space and Return move the keyboard to, when the strip has one.
    var choice: WorkshopChoice? {
        switch self {
        case let .one(_, choice), let .several(_, choice): choice
        case .summary, .locked: nil
        }
    }
}

/// The strip's Visibility choice for the chosen apps.
nonisolated struct WorkshopChoice: Equatable {
    let apps: [IconPaneApp]
    /// The sections the bar has, as the pane lists them.
    let sections: [MenuBarSectionName]
    /// Where the stage draws each app, by app ID.
    var shown = [String: MenuBarSectionName]()

    /// The section every chosen app is drawn in, or nil when they differ, so no pill shows as chosen.
    var shared: MenuBarSectionName? {
        let found = Set(apps.map { shown[$0.id] ?? $0.section })
        return found.count == 1 ? found.first : nil
    }

    /// The pill after or before the chosen one, for the arrows; the first one while the apps differ.
    func neighbour(_ step: Int) -> MenuBarSectionName? {
        guard let shared, let index = sections.firstIndex(of: shared) else { return sections.first }
        return sections.indices.contains(index + step) ? sections[index + step] : nil
    }

    /// The sections the Pocket's toolbar offers, in the pane's order: each one a chosen app can go to and isn't drawn
    /// in already.
    var destinations: [MenuBarSectionName] {
        sections.filter { section in apps.contains { $0.canGo(to: section) && (shown[$0.id] ?? $0.section) != section } }
    }

    /// Choosing section moves every chosen app that can go there.
    func change(to section: MenuBarSectionName, in content: IconPaneContent) -> WorkshopChange? {
        WorkshopChange.send(apps, to: section, in: content)
    }
}
