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
    /// Those set to hide when there is no room go first, then one more app when that is enough, the narrowest such, else
    /// every one. `widths` is by app, empty when unknown.
    static func switchedOff(
        drawnVisible: [String],
        authoredVisible: [String] = [],
        clickedApp: String,
        concealed: Set<String>,
        need: CGFloat,
        free: CGFloat,
        arrowUp: Bool,
        widths: [String: CGFloat] = [:],
        isRoomCertain: Bool = true,
        leavingFirst: Set<String> = []
    ) -> Set<String> {
        guard arrowUp || need > free else { return [] }
        let candidates = drawnVisible.map(MenuBarItemTag.canonicalPersistentIdentifier)
        let movable = Set(candidates.filter { !ItemConcealment.isConcealed($0, in: concealed) }.map(FoldedAbsentees.namespace))
            .filter { $0 != clickedApp && FoldedAbsentees.isMovable(namespace: $0) }
        func narrowest(of apps: Set<String>, free: CGFloat) -> String? {
            apps.sorted().filter { free + (widths[$0] ?? 0) >= need }.min { widths[$0] ?? 0 < widths[$1] ?? 0 }
        }
        let first = movable.intersection(leavingFirst)
        let freeAfterFirst = first.reduce(free) { $0 + (widths[$1] ?? 0) }
        let owners: Set<String> = if arrowUp {
            movable
        } else if let one = narrowest(of: first, free: free) {
            [one]
        } else if freeAfterFirst >= need {
            first
        } else if isRoomCertain, let one = narrowest(of: movable.subtracting(first), free: freeAfterFirst) {
            first.union([one])
        } else {
            movable
        }
        return Set((candidates + authoredVisible.map(MenuBarItemTag.canonicalPersistentIdentifier)).filter {
            owners.contains(FoldedAbsentees.namespace(of: $0)) && !ItemConcealment.isConcealed($0, in: concealed)
        })
    }
}
