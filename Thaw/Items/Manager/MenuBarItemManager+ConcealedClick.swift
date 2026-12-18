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
        // Nil until a method shows the item, which then stays shown for the rest.
        var isDrawn: Bool?
        for attempt in ConcealedItemOpenMethod.openAttempts(
            for: mouseButton,
            learned: learned,
            onAnotherDisplay: otherDisplay != nil,
            pressEndsApp: pressEndsApp
        ) {
            if attempt[0].showsItem, isDrawn == nil {
                isDrawn = await showConcealedItem(item, on: otherDisplay ?? Bridging.activeMenuBarDisplayID, controller: controller)
            }
            let opened: ConcealedItemOpenMethod? = switch attempt[0] {
            case .pressInPlace:
                await pressShownConcealedItem(item, isDrawn: isDrawn == true) ? .pressInPlace : nil
            case .showMenuInPlace:
                await pressConcealedItemInPlace(item, method: .showMenuInPlace) ? .showMenuInPlace : nil
            case .revealAndPress, .revealAndClick:
                await clickRevealedItem(item: item, with: mouseButton, on: otherDisplay, trying: attempt)
            }
            if let opened {
                await handBackReveal(of: item, opened: opened, wasShown: isDrawn != nil, controller: controller)
                menusOpenedByClick[key] = ownerMenuWindowIDs(item).subtracting(menusBefore)
                LearnedOpenMethods.standard.record(opened, for: identity, clickedWith: mouseButton, fromAnotherDisplay: otherDisplay != nil)
                return .completed(reactionObserved: true)
            }
            MenuBarItemManager.diagLog.debug(
                "clickConcealedItem: \(attempt.map(\.rawValue)) did not open \(item.logString); trying the next method"
            )
        }

        // Nothing opened it. Leave it in the bar for the temporary-show
        // interval so the user can click the real icon.
        LearnedOpenMethods.standard.record(nil, for: identity, clickedWith: mouseButton, fromAnotherDisplay: otherDisplay != nil)
        MenuBarItemManager.diagLog.warning(
            "clickConcealedItem: no method opened \(item.logString); leaving it shown in the menu bar"
        )
        if isDrawn == nil {
            controller.revealItemTemporarily(item.uniqueIdentifier)
        }
        controller.scheduleTemporaryItemConcealUnlessHeld(item.uniqueIdentifier)
        return .activationFailed
    }

    /// Hands back the reveal a click made once a method opened the item, after the menu has had a moment to open.
    @MainActor
    private func handBackReveal(
        of item: MenuBarItem, opened: ConcealedItemOpenMethod, wasShown: Bool, controller: any MenuBarSectionControlling
    ) async {
        MenuBarItemManager.diagLog.info("clickConcealedItem: opened \(item.logString) via \(opened.rawValue)")
        guard wasShown else { return }
        // Let the menu open before the conceal starts waiting for it to close.
        await eventSleep(for: Constants.MenuBarTuning.thawBarPostClickSettle)
        controller.scheduleTemporaryItemConcealUnlessHeld(item.uniqueIdentifier)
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

    /// Shows a concealed item where it sits for every method that needs it shown, and returns whether
    /// MenuBarAgent draws it where a press reaches it. A slid-away bar draws nothing until a click brings
    /// it in, so it is not waited for. On a full bar macOS can fold the item behind the overflow control,
    /// which is opened then.
    private func showConcealedItem(
        _ item: MenuBarItem, on barDisplay: CGDirectDisplayID, controller: any MenuBarSectionControlling
    ) async -> Bool {
        // The menu-open check takes what it sees on its first look as already there; look before the menu opens.
        _ = await menuOpenMonitor.isAnyMenuOpen()
        controller.revealItemTemporarily(item.uniqueIdentifier)
        // The runtime drops a reveal that undoes a recent conceal as a flap; this one answers a click.
        controller.refresh(forceRestrictionPulse: false, forceReapply: true)
        await eventSleep(for: Constants.MenuBarTuning.thawBarRevealSettle)
        guard MenuBarItemImageCache.isMenuBarOnScreen(displayID: barDisplay) else { return false }
        let pid = resolvedPID(for: item)
        let wait = Constants.MenuBarTuning.thawBarRevealAXWait
        if await MenuBarAXQueries.waitForDrawnStatusItem(pid: pid, timeout: wait) {
            return true
        }
        guard await MenuBarAXQueries.expandOverflowFolding(pid: pid, on: barDisplay) else { return false }
        MenuBarItemManager.diagLog.info("clickConcealedItem: opened the overflow control \(item.logString) was folded behind")
        return await MenuBarAXQueries.waitForDrawnStatusItem(pid: pid, timeout: wait)
    }

    /// Presses a concealed item showConcealedItem has shown, and returns whether the owner reacted. A press on an item
    /// the bar does not draw leaves MenuBarAgent holding a selection that keeps the bar on screen whenever it should
    /// hide, also later in a full-screen app, until MenuBarAgent restarts. With the bar slid away there is nothing to
    /// press; with it on screen an item still undrawn has no room on the bar, and the press it always had is the only
    /// way to open it.
    private func pressShownConcealedItem(_ item: MenuBarItem, isDrawn: Bool) async -> Bool {
        guard isDrawn || MenuBarItemImageCache.isMenuBarOnScreen(displayID: Bridging.activeMenuBarDisplayID) else {
            return false
        }
        return await pressConcealedItemInPlace(item)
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
