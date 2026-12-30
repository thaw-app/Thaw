//
//  RevealRoomPlan.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

nonisolated enum RevealRoomPlan {
    /// Measured room, overflow-arrow state, and known per-app widths for a reveal pass.
    struct Room {
        let need: CGFloat
        let free: CGFloat
        let arrowUp: Bool
        var widths: [String: CGFloat] = [:]
        var isRoomCertain = true
    }

    /// None when the measured room holds the app; `room.need` has a margin. With the arrow up there is no room.
    /// Those set to hide when there is no room go first, then one more app when that is enough, the narrowest such, else
    /// every one. `room.widths` is by app, empty when unknown.
    static func switchedOff(
        drawnVisible: [String],
        authoredVisible: [String] = [],
        clickedApp: String,
        concealed: Set<String>,
        room: Room,
        leavingFirst: Set<String> = []
    ) -> Set<String> {
        guard room.arrowUp || room.need > room.free else { return [] }
        let candidates = drawnVisible.map(MenuBarItemTag.canonicalPersistentIdentifier)
        let movable = Set(candidates.filter { !ItemConcealment.isConcealed($0, in: concealed) }.map(FoldedAbsentees.namespace))
            .filter { $0 != clickedApp && FoldedAbsentees.isMovable(namespace: $0) }
        func narrowest(of apps: Set<String>, free: CGFloat) -> String? {
            apps.sorted().filter { free + (room.widths[$0] ?? 0) >= room.need }.min { room.widths[$0] ?? 0 < room.widths[$1] ?? 0 }
        }
        let first = movable.intersection(leavingFirst)
        let freeAfterFirst = first.reduce(room.free) { $0 + (room.widths[$1] ?? 0) }
        let owners: Set<String> = if room.arrowUp {
            movable
        } else if let one = narrowest(of: first, free: room.free) {
            [one]
        } else if freeAfterFirst >= room.need {
            first
        } else if room.isRoomCertain, let one = narrowest(of: movable.subtracting(first), free: freeAfterFirst) {
            first.union([one])
        } else {
            movable
        }
        return Set((candidates + authoredVisible.map(MenuBarItemTag.canonicalPersistentIdentifier)).filter {
            owners.contains(FoldedAbsentees.namespace(of: $0)) && !ItemConcealment.isConcealed($0, in: concealed)
        })
    }
}
