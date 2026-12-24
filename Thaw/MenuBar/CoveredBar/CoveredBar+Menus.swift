//
//  CoveredBar+Menus.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawAXProvider

extension CoveredBar {
    /// A clicked item's timer can hide it while its pictures are taken.
    func showAgain(_ app: [MenuBarItem], beneath cover: CoverSession) async {
        guard !Task.isCancelled, !cover.isBarWanted, let lead = app.first, app.allSatisfy(controller.isEffectivelyConcealed) else { return }
        revealed = app
        await manager.seatAndRevealTemporarily(lead, controller: controller)
        controller.refresh(forceRestrictionPulse: false, forceReapply: true)
    }
}

extension BarCover {
    func hidesMenus(items: [MenuBarItem]) -> Bool {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == displayID }),
              let edge = OverflowSlackCheck.laneLeadingEdge(MenuBarCapacitySnapshot.capture(on: screen, items: items))
        else { return false }
        return edge > layout.region.minX + 1
    }
}

/// An app coming to the front can have longer menus than the one the cover was made beside, a moment later.
nonisolated struct FrontAppLooks {
    static let times: [Duration] = [.zero, .milliseconds(300), .seconds(1)]

    private var front: pid_t?
    private var since: ContinuousClock.Instant
    private var taken = times.count

    init(front: pid_t?, at now: ContinuousClock.Instant) {
        self.front = front
        since = now
    }

    mutating func isDue(front now: pid_t?, at time: ContinuousClock.Instant) -> Bool {
        if now != front {
            front = now
            since = time
            taken = 0
        }
        guard taken < Self.times.count, since.duration(to: time) >= Self.times[taken] else { return false }
        taken += 1
        return true
    }
}
