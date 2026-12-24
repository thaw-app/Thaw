//
//  CoveredBar+Clicks.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

extension CoveredBar {
    /// Handed from willOpen to didOpen.
    struct Opening {
        let cover: CoverSession
        /// Set when willOpen showed it.
        var shown: String?
        /// Set while the bar beside the app may not have settled though nothing moves the app any more.
        var leaving: Set<pid_t>?
        /// True for an item of Visible that is on the bar as it is.
        var opensShownItem = false
    }

    /// When the item fits beside the others, those come back first, so all the bar does is gain an item.
    /// `showsAtOnce` shows it along with them, since each change takes macOS most of a second.
    func willOpen(_ item: MenuBarItem, showsAtOnce: Bool = false) async -> Opening? {
        let previous = task
        previous?.cancel()
        task = nil
        guard let cover else { return nil }
        await previous?.value
        guard self.cover === cover, mayOpen(item, beneath: cover) else { return nil }
        // Until the item is there, a press on the still would land on whatever is beneath it.
        cover.claim()
        let isRevealed = revealed.contains { $0.tag.namespace == item.tag.namespace }
        cover.openings += 1
        // An item of Visible that has no room is on the bar only because the cover shows it.
        let opensShownItem = !isRevealed && !controller.isEffectivelyConcealed(item) && controller.authoredSection(for: item.uniqueIdentifier) == .visible
        guard !opensShownItem else {
            await returnEverything()
            return Opening(cover: cover, opensShownItem: true)
        }
        if isRevealed, showsAtOnce {
            manager.handRevealRoom(to: item, controller: controller)
            Self.show(item.uniqueIdentifier, alongside: manager.itemsSharingSwitch(with: item).map(\.uniqueIdentifier), insteadOf: revealed.first?.uniqueIdentifier, controller: controller)
            revealed = []
            shownForClicks[item.uniqueIdentifier, default: 0] += 1
            await waitUntilStill(item, beneath: cover, othersReturn: false)
            return Opening(cover: cover, shown: item.uniqueIdentifier)
        }
        // Two items of one app shown at a time would leave one shown for good: the click hides only its own.
        if revealed.first?.uniqueIdentifier != item.uniqueIdentifier { concealRevealed() }
        if !isRevealed, manager.fits(item, inFree: cover.free) {
            manager.overflowRevealRoom.knownFree = cover.free
            // One that sits among the others would move them, so they have to be back first.
            let isShownNow = showsAtOnce && manager.comesOutLeft(item)
            if isShownNow { await manager.seatForReveal(item) }
            await handBackRoom()
            if isShownNow {
                manager.revealTemporarily(item.uniqueIdentifier, controller: controller)
                controller.refresh(forceRestrictionPulse: false, forceReapply: true)
                shownForClicks[item.uniqueIdentifier, default: 0] += 1
                await waitUntilStill(item, beneath: cover, othersReturn: true)
                return Opening(cover: cover, shown: item.uniqueIdentifier, leaving: item.reactionPIDs)
            }
            if await cover.waitForItems(for: Self.clickLimit, isForClick: true, while: { true }) { manager.overflowItemsAreDrawn() }
        } else {
            manager.handRevealRoom(to: item, controller: controller)
        }
        return Opening(cover: cover)
    }

    /// A menu may be open beneath clear covers, so the still never shows again: another app's item opens without them.
    private func mayOpen(_ item: MenuBarItem, beneath cover: CoverSession) -> Bool {
        guard cover.isClear, !revealed.contains(where: { $0.tag.namespace == item.tag.namespace }) else { return true }
        if !leavesBarToShownItem() { uncover() }
        return false
    }

    /// On the bar already, it can be opened as it is.
    func hasShown(_ item: MenuBarItem) -> Bool {
        shownForClicks[item.uniqueIdentifier] != nil
    }

    /// The icon has to be in sight before its menu is. Only what can still move the clicked item holds it up:
    /// macOS lists an app that is gone for up to 1.5 seconds, and each click would pay for that.
    func willPress(_ item: MenuBarItem) async {
        guard let cover, cover.isHandedOver, !cover.isClear else { return }
        let owners = item.reactionPIDs
        // willOpen has waited for one it showed.
        if !hasShown(item) {
            let leaving = Set(manager.overflowRevealRoom.added.map(FoldedAbsentees.namespace)).subtracting([item.tag.namespace.description])
            let places = await cover.waitForClicked(owners, othersReturn: leaving.isEmpty, leaving: leaving, for: Self.pressLimit)
            if places.isEmpty { diagLog.debug("showing \(item.logString) before the bar beneath stood still") }
        }
        await cover.waitForSlide(of: owners)
        guard self.cover === cover else { return }
        cover.lift()
        // The covers let clicks through only once the window server has heard of it.
        try? await Task.sleep(for: .milliseconds(60))
    }

    /// In this order the app stays on: switched off and on again, it can take seconds to answer.
    static func show(_ identifier: String, alongside companions: [String] = [], insteadOf shown: String?, controller: any MenuBarSectionControlling) {
        guard identifier != shown else { return }
        controller.revealItemTemporarily(identifier, alongside: companions)
        if let shown { controller.concealTemporarilyRevealedItemUnlessHeld(shown) }
    }

    /// A menu does not follow its icon.
    private func waitUntilStill(_ item: MenuBarItem, beneath cover: CoverSession, othersReturn: Bool) async {
        let start = ContinuousClock.now
        let places = await cover.waitForClicked(item.reactionPIDs, othersReturn: othersReturn, for: Self.clickLimit)
        let drawn = start.duration(to: .now)
        // The app hears of its item's place from macOS, and opens the menu where it believes the item is.
        let deadline = SuspendingClock.now + Self.ownerLimit
        var isKnown = false
        while !places.isEmpty, !isKnown, deadline > .now, !Task.isCancelled {
            guard let own = await ClickBoundsRead.ownApp(of: item)?.first(where: { $0.hasSameIdentity(as: item) }) else { break }
            isKnown = places.contains { abs($0.midX - own.bounds.midX) < 3 }
            if !isKnown { try? await Task.sleep(for: .milliseconds(40)) }
        }
        diagLog.debug("clicked \(item.logString): at \(places.map(\.minX)) after \(drawn), its app agrees: \(isKnown) after \(start.duration(to: .now))")
    }

    /// `handed` is what willOpen returned: a slow item can finish after the Thaw Bar was opened again.
    func didOpen(_ item: MenuBarItem, under handed: Opening?) {
        if let shown = handed?.shown, let count = shownForClicks[shown] { shownForClicks[shown] = count > 1 ? count - 1 : nil }
        // Counted on the covers the click began under: a later cover is not held up by a click that is not its own.
        if let began = handed?.cover { began.openings = max(began.openings - 1, 0) }
        guard let cover, cover === handed?.cover else { return resumeIfIdle() }
        // Opened in place, the item was not shown by the click, so what the cover shows is still for us to hide.
        let shownByCover = revealed.first
        revealed = []
        if let shownByCover {
            controller.scheduleTemporaryItemConcealUnlessHeld(shownByCover.uniqueIdentifier)
            manager.handRevealRoom(to: shownByCover, controller: controller, isClickOver: true)
        }
        // Another click under way still has its item to show and press, and puts the bar right when it ends.
        guard cover.openings == 0 else { return }
        putRight(after: item, under: handed, shownByCover: shownByCover, beneath: cover)
    }

    /// An item on the bar stays while it is open. Otherwise the covers go once the others are back.
    private func putRight(after item: MenuBarItem, under handed: Opening?, shownByCover: MenuBarItem?, beneath cover: CoverSession) {
        let clicked = handed?.leaving
        let opensShownItem = handed?.opensShownItem == true
        replaceTask { covered in
            let isValid = { covered.mayStay(cover) }
            if !opensShownItem, !covered.controller.isEffectivelyConcealed(item) {
                if let clicked, await cover.waitForItems(for: Self.clickLimit, isForClick: true, besides: clicked, while: isValid) { covered.manager.overflowItemsAreDrawn() }
                guard !Task.isCancelled else { return }
                let isSameApp = shownByCover?.tag.namespace == item.tag.namespace
                await covered.stayForMenu(of: item, shown: isSameApp ? shownByCover ?? item : item, beneath: cover)
                return await covered.resumePictures()
            }
            // Not on the bar and with no menu open, the item has nothing the still could hide, and the others come back behind it.
            if cover.isClear, covered.controller.isEffectivelyConcealed(item), await covered.isClosed(item) { cover.takeBack() }
            // Some items open their menu without being shown, and then need no room.
            if shownByCover == nil, covered.controller.isEffectivelyConcealed(item), !covered.manager.overflowRevealRoom.added.isEmpty {
                await covered.handBackRoom()
                if await cover.waitForItems(for: Self.clickLimit, while: isValid) { covered.manager.overflowItemsAreDrawn() }
            }
            // Opened as soon as it stood still, the item can be there before the others are.
            if opensShownItem || clicked != nil, await cover.waitForItems(for: Self.clickLimit, besides: clicked ?? [], while: isValid) { covered.manager.overflowItemsAreDrawn() }
            await cover.waitForSlide(while: isValid)
            guard !Task.isCancelled else { return }
            covered.uncover()
            await covered.resumePictures()
        }
    }

    /// Only one item at a time is shown for a moment, and the click hides its own again.
    func clickDidReveal() {
        if cover?.isHandedOver == true { revealed = [] }
    }

    /// The menu bar comes back once the Thaw Bar has closed.
    func press(with event: NSEvent) {
        appState.menuBarManager.thawBarPanelIfCreated?.hide(dismissedBy: MousePress(event))
    }
}

extension MenuBarItemManager {
    /// Has to happen before the item is shown.
    func seatForReveal(_ item: MenuBarItem) async {
        let seats: OverflowReturnSeats = overflowPassState.part()
        let app = item.tag.namespace.description
        // Before as well: a pass that runs during the wait below must not bring the app back as it stands.
        seats.forget(app)
        await seatBeforeReveal(item)
        await orderAppRowsBeforeReveal(item)
        seats.forget(app)
    }

    /// Shows a concealed item for a click, its rows seated first.
    func seatAndRevealTemporarily(_ item: MenuBarItem, controller: any MenuBarSectionControlling) async {
        await seatForReveal(item)
        revealTemporarily(item.uniqueIdentifier, controller: controller)
        coveredBar?.clickDidReveal()
    }
}
