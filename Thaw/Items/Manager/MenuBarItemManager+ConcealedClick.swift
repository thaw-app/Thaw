//
//  MenuBarItemManager+ConcealedClick.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import CoreGraphics
import MenuBarModel
import ThawAXProvider

// MARK: - Concealed Item Click

extension MenuBarItemManager {
    /// Opens a concealed item without lending it a seat beside Thaw's icon:
    /// every method presses or reveals the item where it sits. Apps answer
    /// different methods, so they are tried cheapest-first and the one that
    /// worked is remembered. Electron tray items take an AX press.
    /// Returns .completed or .activationFailed; callers that only want the click can ignore it.
    @MainActor
    @discardableResult
    func clickConcealedItem(
        item: MenuBarItem,
        with mouseButton: CGMouseButton,
        on displayID: CGDirectDisplayID
    ) async -> MenuBarItemActivationOutcome {
        let item = ItemOwnerLookup.resolving(item)
        repairs.interruptAutomaticWork(by: .userClickedItem)
        guard let controller = sectionController else { return .activationFailed }

        // A press opens the menu on the active bar, so an item opened from another display is clicked there.
        let otherDisplay = displayID != Bridging.activeMenuBarDisplayID ? displayID : nil

        // A visible-authored item can still be concealed by the automatic-overflow
        // set, which hides it through the same assertion the hidden sections use.
        let section = controller.section(for: item)
        let isEffectivelyConcealed = controller.isEffectivelyConcealed(item)
        // A visible item macOS is not drawing cannot be clicked where its
        // frame says it is; that seat belongs to something else.
        let isNotShown = itemsNotShownOnBarTags.contains(item.tag)
        guard section != .visible || isEffectivelyConcealed || isNotShown else {
            // Electron/Chromium tray items ignore a synthetic click wherever they
            // sit and take an AX press; other apps' normal click preserves their toggle.
            if mouseButton == .left, isElectronItem(item), beginPress(on: item), await pressItemViaAccessibility(item) {
                MenuBarItemManager.diagLog.info(
                    "clickConcealedItem: opened visible \(item.logString) via AX press"
                )
                // The press landed; nothing here watches what the owner did with it.
                return .completed(reactionObserved: false)
            }
            if mouseButton == .left {
                return await openShownItem(item)
            }
            guard let reaction = try? await click(item: item, with: mouseButton) else {
                return .activationFailed
            }
            return .completed(reactionObserved: reaction.didReact)
        }

        // Closing an open menu removes a window, which reads as no reaction;
        // without this the fallbacks would reopen it.
        let key = item.canonicalIdentifier
        let menusBefore = ownerMenuWindowIDs(item)
        if mouseButton == .left, let opened = menusOpenedByClick[key], !opened.isDisjoint(with: menusBefore) {
            menusOpenedByClick[key] = nil
            let reacted = await pressConcealedItemInPlace(item)
            MenuBarItemManager.diagLog.info(
                "clickConcealedItem: \(item.logString) had its menu open; pressed once to close it"
            )
            return .completed(reactionObserved: reacted)
        }

        return await openConcealedItemByMethod(
            item,
            with: mouseButton,
            on: otherDisplay,
            key: key,
            menusBefore: menusBefore,
            controller: controller
        )
    }

    /// Opens an item macOS draws in the bar with a left click. The press needs no pointer move, so
    /// it goes first; an app that takes it without opening anything gets a real click, and what
    /// worked is remembered as for a concealed item. See ClickAttemptPolicy.shownItemOpening(learned:).
    @MainActor
    private func openShownItem(_ item: MenuBarItem) async -> MenuBarItemActivationOutcome {
        let identity = openMethodIdentity(for: item)
        let opening = ClickAttemptPolicy.shownItemOpening(learned: LearnedOpenMethods.standard.method(for: identity))
        // Taken before the press, so a window it opens or closes late still counts when the click is judged.
        let snapshot = ClickReactionVerifier.snapshot(for: item)
        let windowsBefore = ownerWindowIDs(item)
        var pressReacted: Bool?
        if opening != .clickOnly {
            switch await pressShownItem(item, against: snapshot, windowsBefore: windowsBefore, waitsForLateOpen: opening != .pressOnly) {
            case .reacted:
                LearnedOpenMethods.standard.learn(ClickAttemptPolicy.shownItemLesson(pressReacted: true, clickReacted: nil), for: identity)
                return .completed(reactionObserved: true)
            case .quiet where opening == .pressOnly:
                LearnedOpenMethods.standard.learn(.endsRuns, for: identity)
                return .completed(reactionObserved: false)
            case .quiet:
                pressReacted = false
            case .missed:
                break
            }
        }
        var clickReacted: Bool?
        if let reaction = try? await click(item: item, with: .left, pressFirst: false) {
            clickReacted = reaction.didReact
            if !reaction.didReact, await reactedLate(item, against: snapshot, windowsBefore: windowsBefore) {
                clickReacted = true
                failureLedger.recordSuccess(for: item)
            }
        }
        LearnedOpenMethods.standard.learn(ClickAttemptPolicy.shownItemLesson(pressReacted: pressReacted, clickReacted: clickReacted), for: identity)
        guard let clickReacted else { return .activationFailed }
        return .completed(reactionObserved: clickReacted)
    }

    /// What pressing a shown item came to.
    private enum ShownItemPress {
        /// The owner was seen reacting, or the press closed one of its windows.
        case reacted
        /// The press landed and nothing was seen.
        case quiet
        /// The press did not land.
        case missed
    }

    /// Presses a shown item. waitsForLateOpen gives a quiet press the late budget before it counts
    /// as quiet, so the click that follows can't close a menu that was slow to open.
    @MainActor
    private func pressShownItem(
        _ item: MenuBarItem,
        against snapshot: ClickReactionVerifier.Snapshot,
        windowsBefore: Set<CGWindowID>,
        waitsForLateOpen: Bool
    ) async -> ShownItemPress {
        guard beginPress(on: item), let press = await MenuBarItemDirectPresser.press(item: item) else {
            return .missed
        }
        if press.didReact || ClickAttemptPolicy.closedAWindow(before: windowsBefore, after: ownerWindowIDs(item)) {
            failureLedger.recordSuccess(for: item)
            return .reacted
        }
        guard waitsForLateOpen else {
            return .quiet
        }
        if await reactedLate(item, against: snapshot, windowsBefore: windowsBefore) {
            failureLedger.recordSuccess(for: item)
            return .reacted
        }
        MenuBarItemManager.diagLog.debug("\(item.logString) took the press but was not seen reacting; clicking it")
        return .quiet
    }

    /// Whether a shown item reacted within the late budget: one of the owner's windows closed, or
    /// it put up a new one. A closed window is checked first: only a new one ends the wait early.
    @MainActor
    private func reactedLate(
        _ item: MenuBarItem,
        against snapshot: ClickReactionVerifier.Snapshot,
        windowsBefore: Set<CGWindowID>
    ) async -> Bool {
        let closedAWindow = { ClickAttemptPolicy.closedAWindow(before: windowsBefore, after: self.ownerWindowIDs(item)) }
        if closedAWindow() {
            return true
        }
        return await ClickReactionVerifier.verify(against: snapshot, budget: ClickReactionVerifier.lateBudget).didReact || closedAWindow()
    }

    @MainActor
    private func openConcealedItemByMethod(
        _ item: MenuBarItem,
        with mouseButton: CGMouseButton,
        on otherDisplay: CGDirectDisplayID?,
        key: String,
        menusBefore: Set<CGWindowID>,
        controller: any MenuBarSectionControlling
    ) async -> MenuBarItemActivationOutcome {
        // Apps answer different methods, so try them cheapest first, stop at
        // the first one the owner reacts to, and start there next time.
        let identity = openMethodIdentity(for: item)
        let learned = LearnedOpenMethods.standard.method(for: identity)
        let pressEndsApp = LearnedOpenMethods.standard.pressEndsApp(identity)
        let attempts = ConcealedItemOpenMethod.openAttempts(
            for: mouseButton,
            learned: learned,
            onAnotherDisplay: otherDisplay != nil,
            pressEndsApp: pressEndsApp
        )
        // An attempt that fails leaves the item shown for the next one that shows it too, and that
        // one must not reveal it again: a second reveal of the same item undoes the kit's scheduled
        // conceal, and the item stays on the bar for good.
        var alreadyRevealed = false
        for (index, attempt) in attempts.enumerated() {
            let keepRevealed = ConcealedItemOpenMethod.keepsItemRevealed(after: index, in: attempts)
            let opened = await tryOpeningConcealedItem(
                item,
                attempt: attempt,
                with: mouseButton,
                on: otherDisplay,
                controller: controller,
                alreadyRevealed: alreadyRevealed,
                keepRevealed: keepRevealed
            )
            alreadyRevealed = keepRevealed && attempt[0].revealsItem
            if let opened {
                MenuBarItemManager.diagLog.info(
                    "clickConcealedItem: opened \(item.logString) via \(opened.rawValue)"
                )
                menusOpenedByClick[key] = ownerMenuWindowIDs(item).subtracting(menusBefore)
                LearnedOpenMethods.standard.record(opened, for: identity, clickedWith: mouseButton, fromAnotherDisplay: otherDisplay != nil)
                return .completed(reactionObserved: true)
            }
            MenuBarItemManager.diagLog.debug(
                "clickConcealedItem: \(attempt.map(\.rawValue)) did not open \(item.logString); trying the next method"
            )
        }

        // Nothing opened it. Leave it in the bar for the temporary-show
        // interval so the user can click the real icon. The last attempt left it shown when it
        // showed it; a menu opened in place did not, so it is shown here.
        LearnedOpenMethods.standard.record(nil, for: identity, clickedWith: mouseButton, fromAnotherDisplay: otherDisplay != nil)
        MenuBarItemManager.diagLog.warning(
            "clickConcealedItem: no method opened \(item.logString); leaving it shown in the menu bar"
        )
        if attempts.last?.first?.revealsItem != true {
            await seatBeforeReveal(item)
            controller.revealItemTemporarily(item.uniqueIdentifier)
            // The runtime drops a reveal that undoes a recent conceal as a flap; this one answers a click.
            controller.refresh(forceRestrictionPulse: false, forceReapply: true)
        }
        controller.scheduleTemporaryItemConcealUnlessHeld(item.uniqueIdentifier)
        return .activationFailed
    }

    /// One way of opening the item. The item is revealed first unless the way before left it
    /// shown (alreadyRevealed); a second reveal would undo the kit's scheduled conceal.
    @MainActor
    private func tryOpeningConcealedItem(
        _ item: MenuBarItem,
        attempt: [ConcealedItemOpenMethod],
        with mouseButton: CGMouseButton,
        on otherDisplay: CGDirectDisplayID?,
        controller: any MenuBarSectionControlling,
        alreadyRevealed: Bool,
        keepRevealed: Bool
    ) async -> ConcealedItemOpenMethod? {
        switch attempt[0] {
        case .pressInPlace, .showMenuInPlace:
            return await revealAndPressConcealedItem(
                item,
                method: attempt[0],
                controller: controller,
                alreadyRevealed: alreadyRevealed,
                keepRevealed: keepRevealed
            ) ? attempt[0] : nil
        case .revealAndPress, .revealAndClick:
            return await revealInPlaceAndClick(
                item: item,
                with: mouseButton,
                on: otherDisplay,
                trying: attempt,
                controller: controller,
                alreadyRevealed: alreadyRevealed,
                keepRevealed: keepRevealed
            )
        }
    }

    /// The owner's windows on screen at pop-up menu level. Not the status bar
    /// level, which also holds the owner's own icons.
    private func ownerMenuWindowIDs(_ item: MenuBarItem) -> Set<CGWindowID> {
        ownerWindowIDs(item) { WindowLevelPredicates.isPopUpMenu(layer: $0.layer) }
    }

    /// The owner's windows on screen that pass include, at any level when it is left out.
    private func ownerWindowIDs(_ item: MenuBarItem, where include: (WindowInfo) -> Bool = { _ in true }) -> Set<CGWindowID> {
        let pids = item.reactionPIDs
        let windowIDs = Bridging.getWindowList(option: .onScreen)
        let windows = autoreleasepool {
            WindowInfo.createWindows(from: windowIDs).filter { window in
                pids.contains(window.ownerPID) && include(window)
            }
        }
        return Set(windows.map(\.windowID))
    }

    /// Shows a concealed item where it sits, presses it once the bar draws it and returns whether
    /// the owner reacted. A press on an item the bar does not draw leaves MenuBarAgent holding a
    /// selection that keeps the bar on screen whenever it should hide, also later in a
    /// full-screen app, until MenuBarAgent restarts. The reveal is handed back like
    /// revealInPlaceAndClick's, except that a failed press leaves the item shown when keepRevealed,
    /// for the next method, and an item the method before left shown (alreadyRevealed) is not revealed
    /// again. A right click's menu is still opened where the item is parked.
    private func revealAndPressConcealedItem(
        _ item: MenuBarItem,
        method: ConcealedItemOpenMethod,
        controller: any MenuBarSectionControlling,
        alreadyRevealed: Bool = false,
        keepRevealed: Bool = false
    ) async -> Bool {
        guard method == .pressInPlace else {
            return await pressConcealedItemInPlace(item, method: method)
        }
        let identifier = item.uniqueIdentifier
        // The menu-open check takes what it sees on its first look as already there; look before the menu opens.
        _ = await menuOpenMonitor.isAnyMenuOpen()
        if !alreadyRevealed {
            await seatBeforeReveal(item)
            controller.revealItemTemporarily(identifier)
            // The runtime drops a reveal that undoes a recent conceal as a flap; this one answers a click.
            controller.refresh(forceRestrictionPulse: false, forceReapply: true)
        }
        await eventSleep(for: Constants.MenuBarTuning.thawBarRevealSettle)
        // No press until the bar draws it: an undrawn press is the one that strands the bar. With the
        // bar slid away there is nothing to press; with it on screen an item still undrawn has no room
        // on the bar, and the press it always had is the only way to open it.
        let drawn = await MenuBarAXQueries.waitForDrawnStatusItem(pid: resolvedPID(for: item), timeout: Constants.MenuBarTuning.thawBarRevealAXWait)
        let barDisplay = Bridging.activeMenuBarDisplayID
        guard drawn || MenuBarItemImageCache.isMenuBarOnScreen(displayID: barDisplay), await pressConcealedItemInPlace(item) else {
            if !keepRevealed {
                Self.handBackPressReveal(identifier, pressed: false, controller: controller)
            }
            return false
        }
        // Let the menu open before the conceal starts waiting for it to close.
        await eventSleep(for: Constants.MenuBarTuning.thawBarPostClickSettle)
        Self.handBackPressReveal(identifier, pressed: true, controller: controller)
        return true
    }

    /// Hands back the reveal a press made: after the menu it opened, or at once when it opened
    /// nothing. An item a module holds shown with thaw://reveal-item?hold=true stays shown.
    static func handBackPressReveal(
        _ identifier: String,
        pressed: Bool,
        controller: any MenuBarSectionControlling,
        holds: HeldItemReveals? = .current
    ) {
        if pressed {
            controller.scheduleTemporaryItemConcealUnlessHeld(identifier, holds: holds)
        } else {
            controller.concealTemporarilyRevealedItemUnlessHeld(identifier, holds: holds)
        }
    }

    /// Presses the item's AX element without revealing it. Returns whether the
    /// owner reacted. The extras-bar press is frame-matched, so it goes first;
    /// the hosted press covers MenuBarAgent's parked, frameless elements.
    private func pressConcealedItemInPlace(_ item: MenuBarItem, method: ConcealedItemOpenMethod = .pressInPlace) async -> Bool {
        if method == .showMenuInPlace {
            return await InPlaceMenuOpener.showMenu(for: item, pid: resolvedPID(for: item))
        }
        guard beginPress(on: item) else {
            return false
        }
        let snapshot = ClickReactionVerifier.snapshot(for: item)
        let ownPress = await pressItemViaAccessibility(item)
        var pressed = ownPress
        if !pressed {
            pressed = await MenuBarAXQueries.pressHostedItem(sourcePID: resolvedPID(for: item))
        }
        guard pressed else {
            MenuBarItemManager.diagLog.debug(
                "pressInPlace: no press landed for \(item.logString) pid=\(resolvedPID(for: item)) owner=\(item.ownerPID) bounds=\(item.bounds)"
            )
            return false
        }
        let reaction = await ClickReactionVerifier.verifyAllowingLateOpen(against: snapshot)
        MenuBarItemManager.diagLog.debug(
            "pressInPlace: pressed \(item.logString) via \(ownPress ? "own bar" : "hosted"); reacted=\(reaction.didReact)"
        )
        return reaction.didReact
    }
}
