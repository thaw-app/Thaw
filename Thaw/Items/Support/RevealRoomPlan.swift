//
//  RevealRoomPlan.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

nonisolated enum RevealRoomPlan {
    /// None when the measured room holds the app; `need` has a margin. With the arrow up there is no room.
    /// One app when its width is enough, the narrowest such, else every one. `widths` is by app, empty when unknown.
    static func switchedOff(
        drawnVisible: [String],
        authoredVisible: [String] = [],
        clickedApp: String,
        concealed: Set<String>,
        need: CGFloat,
        free: CGFloat,
        arrowUp: Bool,
        widths: [String: CGFloat] = [:]
    ) -> Set<String> {
        guard arrowUp || need > free else { return [] }
        let candidates = drawnVisible.map(MenuBarItemTag.canonicalPersistentIdentifier)
        let movable = Set(candidates.filter { !ItemConcealment.isConcealed($0, in: concealed) }.map(FoldedAbsentees.namespace))
            .filter { $0 != clickedApp && FoldedAbsentees.isMovable(namespace: $0) }
        let enough = arrowUp ? nil : movable.sorted().filter { free + (widths[$0] ?? 0) >= need }.min { widths[$0] ?? 0 < widths[$1] ?? 0 }
        let owners = enough.map { [$0] } ?? movable
        return Set((candidates + authoredVisible.map(MenuBarItemTag.canonicalPersistentIdentifier)).filter {
            owners.contains(FoldedAbsentees.namespace(of: $0)) && !ItemConcealment.isConcealed($0, in: concealed)
        })
    }
}
