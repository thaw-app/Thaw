//
//  CoveredBar+Menus.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawAXProvider

/// The cover clears while the item is open and then hides how the bar goes back.
extension CoveredBar {
    /// `shown` is the item of its app that is on the bar for it.
    func stayForMenu(of item: MenuBarItem, shown: MenuBarItem, beneath cover: CoverSession) async {
        manager.takeBackRevealRoom()
        revealed = [shown]
        cover.shownApps.insert(shown.tag.namespace.description)
        // With no other item away for it, the item can stay for as long as the user set.
        var stay = MenuStay(waitsForConceal: manager.overflowRevealRoom.added.isEmpty)
        cover.lift()
        let start = SuspendingClock.now
        var looks = 0
        while !Task.isCancelled {
            // The menu may still be open on the real bar, so its item stays there.
            guard !cover.isBarWanted, !cover.isOutgrown, mayStay(cover) else { return leaveBar(to: shown) }
            let isOpen = await manager.menuOpenMonitor.isMenuOpen(ownedBy: manager.menuPIDs(keepingShown: item))
            // The covers stay clear, since the menu may still be open. What cancelled this decides about the bar.
            guard !Task.isCancelled else { return }
            // Read only where it decides: with others away for the item and none of its menus open.
            let hasPanel = !isOpen && !stay.waitsForConceal && manager.hasPanel(of: item)
            if stay.isOver(isMenuOpen: isOpen, hasWindow: hasPanel, isConcealed: controller.isEffectivelyConcealed(shown), after: start.duration(to: .now)) {
                // Read anew, since that answer can be a moment old: the still never shows again over a menu or panel that is open.
                let nothingIsOpen = await isClosed(item)
                guard !Task.isCancelled else { return }
                guard nothingIsOpen else { return leaveBar(to: shown) }
                break
            }
            looks += 1
            if looks.isMultiple(of: 5) { await cover.refreshLiveSeats() }
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard !Task.isCancelled else { return }
        diagLog.debug("\(item.logString) is done after \(start.duration(to: .now))")
        cover.takeBack()
        await putBack()
    }

    /// Nothing the item opened is open now, and no other item's menu either: the still would lie over that one too. False once cancelled.
    func isClosed(_ item: MenuBarItem) async -> Bool {
        let isMenuOpen = await manager.menuOpenMonitor.isAnyMenuOpen(fresh: true)
        return !Task.isCancelled && !isMenuOpen && !manager.hasPanel(of: item)
    }

    /// The item hides on its own later, or with its room once nothing it opened is open any more.
    func leaveBar(to shown: MenuBarItem) {
        revealed = []
        controller.scheduleTemporaryItemConcealUnlessHeld(shown.uniqueIdentifier)
        manager.handRevealRoom(to: shown, controller: controller, isClickOver: true)
        uncover()
    }

    /// True when the covers were clear for an opened item, whose menu may still be open: they go and the still is not shown again.
    func leavesBarToShownItem() -> Bool {
        guard let cover, cover.isClear, let shown = revealed.first else { return false }
        leaveBar(to: shown)
        return true
    }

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

nonisolated struct MenuStay {
    /// For an item with no menu that can be seen, should nothing hide it again.
    static let longest: Duration = .seconds(30)
    /// A panel that never closes can look like a menu.
    static let longestWithMenu = RevealRoomHold.longestWithMenu
    /// Holds whatever time the user set.
    static let longestAfterMenu = RevealRoomHold.longest

    /// False: others are away for it, so it stays only until nothing it opened is open any more.
    let waitsForConceal: Bool
    private var done = ClickedItemDone()

    init(waitsForConceal: Bool = false) {
        self.waitsForConceal = waitsForConceal
    }

    /// `hasWindow` is for a window that is no menu. While one is up, the item is left to its own timer.
    mutating func isOver(isMenuOpen: Bool, hasWindow: Bool = false, isConcealed: Bool, after elapsed: Duration) -> Bool {
        let isDone = done.isDone(isMenuOpen: isMenuOpen, hasWindow: hasWindow, after: elapsed)
        if isMenuOpen { return elapsed >= Self.longestWithMenu }
        guard waitsForConceal || !isDone else { return true }
        guard done.wasOpen, let closedSince = done.closedSince else { return isConcealed || elapsed >= Self.longest }
        return isDone && (isConcealed || elapsed - closedSince >= Self.longestAfterMenu)
    }
}
