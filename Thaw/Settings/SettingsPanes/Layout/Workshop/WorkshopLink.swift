//
//  WorkshopLink.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

/// The app under the pointer in one of the workshop's two views of the same apps.
nonisolated struct WorkshopPointer: Equatable {
    enum Place: Equatable {
        case stage
        case library
    }

    let app: String
    let place: Place

    /// Whether id lights up in place: in the other view only, so the app under the pointer keeps its own look.
    func lights(_ id: String, in place: Place) -> Bool {
        app == id && self.place != place
    }

    /// The pointer after it leaves id in place. Leaving one app after entering the next keeps the next.
    func leaving(_ id: String, in place: Place) -> Self? {
        app == id && self.place == place ? nil : self
    }
}

/// How much of the bar the stage shows. It starts with every section drawn, so the boundaries between them are
/// there to drag; a click on Thaw's icon folds it, and the selection opens it again for apps it would leave out.
nonisolated struct WorkshopStageReveal: Equatable {
    private(set) var chosen = WorkshopReveal.alwaysHidden
    /// How far the selection opened the stage past what was chosen. Given back when the selection clears.
    private(set) var lent: WorkshopReveal?

    var shown: WorkshopReveal {
        max(chosen, lent ?? .collapsed)
    }

    /// The person's own choice. It ends any loan, so clearing the selection never undoes what they chose.
    mutating func choose(_ reveal: WorkshopReveal) {
        chosen = reveal
        lent = nil
    }

    /// The selection's apps are now drawn in sections; none when the selection is empty.
    mutating func follow(_ sections: Set<MenuBarSectionName>) {
        guard !sections.isEmpty else {
            lent = nil
            return
        }
        let needed = WorkshopReveal.showing(sections)
        if needed > shown {
            lent = needed
        }
    }
}
