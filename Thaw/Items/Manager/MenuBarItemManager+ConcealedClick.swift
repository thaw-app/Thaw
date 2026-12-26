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
        noteWindowsBeforeClick(on: item, controller: controller)
        defer { revealRoomClickDidEnd(item) }
        let opensMenu = mouseButton == .left && menusOpenedByClick[item.canonicalIdentifier]?.isDisjoint(with: ownerMenuWindowIDs(item)) != false
        let cover = await coveredBar?.willOpen(item, showsAtOnce: opensMenu && displayID == Bridging.activeMenuBarDisplayID)
        defer { coveredBar?.didOpen(item, under: cover) }

        // A press opens the menu on the active bar, so an item opened from another display is clicked there.
        let otherDisplay = displayID != Bridging.activeMenuBarDisplayID ? displayID : nil

        // A visible-authored item can still be concealed by the automatic-overflow
        // set, which hides it through the same assertion the hidden sections use.
        let section = controller.section(for: item)
        let isEffectivelyConcealed = controller.isEffectivelyConcealed(item)
        // A visible item macOS is not drawing cannot be clicked where its
        // frame says it is; that seat belongs to something else.
        let isNotShown = itemsNotShownOnBarTags.contains(item.tag)
        guard section != .visible || isEffectivelyConcealed || isNotShown || coveredBar?.hasShown(item) == true else {
            await coveredBar?.willPress(item)
            // Electron/Chromium tray items ignore a synthetic click wherever they
            // sit and take an AX press; other apps' normal click preserves their toggle.
            if mouseButton == .left, !clicksForReal(item), isElectronItem(item), beginPress(on: item), await pressItemViaAccessibility(item) {
                MenuBarItemManager.diagLog.info(
                    "clickConcealedItem: opened visible \(item.logString) via AX press"
                )
                // The press landed; nothing here watches what the owner did with it.
                return .completed(reactionObserved: false)
            }
            if mouseButton == .left {
                return clicksForReal(item) ? await clickShownItemForReal(item) : await openShownItem(item)
            }
            guard let reaction = try? await click(item: item, with: mouseButton) else {
                return .activationFailed
            }
            return .completed(reactionObserved: reaction.didReact)
        }

        // A second click closes the menu. Never fall through to a press that reopens it.
        let key = item.canonicalIdentifier
        let menusBefore = ownerMenuWindowIDs(item)
        if mouseButton == .left, let closing = ClickAttemptPolicy.menusToClose(opened: menusOpenedByClick[key], onScreen: menusBefore) {
            menusOpenedByClick[key] = nil
            let reacted = await pressConcealedItemInPlace(item, closing: closing)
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
        guard beginPress(on: item), let press = await MenuBarItemDirectPresser.press(item: item, isMultiItemOwner: hasMultipleOwnedItems(item)) else {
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
    func reactedLate(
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
        let identity = openMethodIdentity(for: item)
        let attempts = ConcealedItemOpenMethod.openAttempts(
            for: mouseButton,
            learned: LearnedOpenMethods.standard.method(for: identity),
            onAnotherDisplay: otherDisplay != nil,
            pressEndsApp: LearnedOpenMethods.standard.pressEndsApp(identity),
            clicksForReal: clicksForReal(item),
            mayIgnoreClick: isElectronItem(item),
            staysQuiet: QuietItems.shared.contains(identity)
        )
        // Prime the menu-open baseline once before any attempt so subsequent press attempts
        // never mistake the newly opened menu for a pre-existing one.
        _ = await menuOpenMonitor.isAnyMenuOpen()
        let attemptContext = ConcealedOpenContext(item: item, mouseButton: mouseButton, otherDisplay: otherDisplay, controller: controller)
        var hasActiveReveal = coveredBar?.hasShown(item) == true
        let windowsBefore = ownerWindowIDs(item)
        let panelsBefore = ownerPanelIDs(item)
        let isNative = host.isNativeHidingActive()
        for attempt in attempts {
            if Task.isCancelled {
                if hasActiveReveal { controller.concealTemporarilyRevealedItemUnlessHeld(item.uniqueIdentifier) }
                return .activationFailed
            }
            let stillRevealed = hasActiveReveal && !controller.isEffectivelyConcealed(item)
            var opened = await runConcealedOpenAttempt(attempt, context: attemptContext, alreadyRevealed: stillRevealed, keepRevealOnFailure: true)
            if opened == nil, attempt == [.revealAndClick], coveredBar?.hasShown(item) == true || clicksForReal(item) {
                opened = await clickAgain(context: attemptContext, windowsBefore: windowsBefore, panelsBefore: panelsBefore)
            }
            if attempt[0].showsItem(nativeHiding: isNative) { hasActiveReveal = opened == nil }
            // A menu that opened is recorded even when the click was cancelled meanwhile, so the next click closes it.
            if let opened {
                if !attempt[0].showsItem(nativeHiding: isNative), hasActiveReveal {
                    controller.scheduleTemporaryItemConcealUnlessHeld(item.uniqueIdentifier)
                }
                MenuBarItemManager.diagLog.info("clickConcealedItem: opened \(item.logString) via \(opened.rawValue)")
                menusOpenedByClick[key] = ownerMenuWindowIDs(item).subtracting(menusBefore)
                LearnedOpenMethods.standard.record(opened, for: identity, clickedWith: mouseButton, fromAnotherDisplay: otherDisplay != nil)
                noteRealClick(openedBy: opened, after: attempts, context: attemptContext, identity: identity)
                return .completed(reactionObserved: true)
            }
            if Task.isCancelled {
                if hasActiveReveal { controller.concealTemporarilyRevealedItemUnlessHeld(item.uniqueIdentifier) }
                return .activationFailed
            }
            MenuBarItemManager.diagLog.debug("clickConcealedItem: \(attempt.map(\.rawValue)) did not open \(item.logString); trying the next method")
        }
        // Nothing opened it. Leave it in the bar for the temporary-show interval.
        LearnedOpenMethods.standard.record(nil, for: identity, clickedWith: mouseButton, fromAnotherDisplay: otherDisplay != nil)
        let posting = attemptContext.posting
        QuietItems.shared.note(clickReacted: posting.wasPosted ? false : nil, pressReacted: posting.pressLanded ? false : nil, for: identity)
        MenuBarItemManager.diagLog.warning("clickConcealedItem: no method opened \(item.logString); leaving it shown in the menu bar")
        if !hasActiveReveal || controller.isEffectivelyConcealed(item) { await seatAndRevealTemporarily(item, controller: controller) }
        controller.scheduleTemporaryItemConcealUnlessHeld(item.uniqueIdentifier)
        return .activationFailed
    }

    /// Whether the item's owner currently manages multiple cached status items, requiring an
    /// exact identity match instead of falling back to a sole visible sibling.
    func hasMultipleOwnedItems(_ item: MenuBarItem) -> Bool {
        itemCache.managedItems.filter { $0.hasSameOwner(as: item) }.count > 1
    }

    /// Resolves a fresh press target after revealing, enforcing exact identity matching for
    /// multi-item owners so a visible sibling is never opened in place of a folded item.
    func resolvedRevealedPressTarget(for item: MenuBarItem, isDrawn: Bool = true) async -> MenuBarItem? {
        await ClickBoundsRead.revealedTarget(for: item, held: itemCache.managedItems, asksEveryApp: isDrawn)
    }

    /// Reveals a concealed item (unless already revealed), waits past Native App Hiding's write
    /// throttle, and expands a collapsed native overflow indicator if the item folded behind it.
    func waitForRevealedItem(
        _ item: MenuBarItem,
        on displayID: CGDirectDisplayID,
        alreadyRevealed: Bool,
        controller: any MenuBarSectionControlling
    ) async -> Bool {
        let revealsNow = !alreadyRevealed || controller.isEffectivelyConcealed(item)
        if revealsNow {
            await seatAndRevealTemporarily(item, controller: controller)
            // The runtime drops a reveal that undoes a recent conceal as a flap; this one answers a click.
            controller.refresh(forceRestrictionPulse: false, forceReapply: true)
            await eventSleep(for: Constants.MenuBarTuning.thawBarRevealSettle)
        }
        guard !Task.isCancelled else { return false }
        let isDrawn = await MenuBarAXQueries.waitForDrawnStatusItem(
            pid: resolvedPID(for: item),
            timeout: revealsNow || coveredBar?.hasShown(item) == true ? Constants.MenuBarTuning.thawBarRevealAXWait : .milliseconds(800),
            displayID: displayID,
            expandNativeOverflow: true,
            expandPartiallyFolded: hasMultipleOwnedItems(item)
        )
        await coveredBar?.willPress(item)
        return isDrawn
    }

    /// The owner's windows on screen at pop-up menu level. Not the status bar
    /// level, which also holds the owner's own icons.
    func ownerMenuWindowIDs(_ item: MenuBarItem) -> Set<CGWindowID> {
        ownerWindowIDs(item) { WindowLevelPredicates.isPopUpMenu(layer: $0.layer) }
    }

    /// The owner's windows on screen that pass include, at any level when it is left out.
    func ownerWindowIDs(_ item: MenuBarItem, where include: (WindowInfo) -> Bool = { _ in true }) -> Set<CGWindowID> {
        let pids = item.reactionPIDs
        let windowIDs = Bridging.getWindowList(option: .onScreen)
        let windows = autoreleasepool {
            WindowInfo.createWindows(from: windowIDs).filter { window in
                pids.contains(window.ownerPID) && include(window)
            }
        }
        return Set(windows.map(\.windowID))
    }

    /// Shows a concealed item where it sits, waits for the bar to draw it, and presses it only then.
    /// Pressing an item MenuBarAgent doesn't draw yet leaves it holding a selection it never lets go
    /// of: the bar then stays over full-screen apps until MenuBarAgent restarts, also when it was on
    /// screen for the press. An item folded behind the native overflow is known to MenuBarAgent, and
    /// waitForDrawnStatusItem unfolds it or counts it as drawn. Right-click opens in place, except under Native hiding.
    func revealAndPressConcealedItem(
        _ item: MenuBarItem,
        method: ConcealedItemOpenMethod,
        on displayID: CGDirectDisplayID = Bridging.activeMenuBarDisplayID,
        alreadyRevealed: Bool = false,
        keepRevealOnFailure: Bool = false,
        posting: ClickPosting? = nil,
        controller: any MenuBarSectionControlling
    ) async -> Bool {
        guard method.showsItem(nativeHiding: host.isNativeHidingActive()) else {
            return await pressConcealedItemInPlace(item, method: method)
        }
        let identifier = item.uniqueIdentifier
        // No press until the bar draws it, however long MenuBarAgent takes: the methods tried next find
        // the item on the bar before they press or click it.
        let drawn = await waitForRevealedItem(item, on: displayID, alreadyRevealed: alreadyRevealed, controller: controller)
        guard !Task.isCancelled else {
            if !keepRevealOnFailure { Self.handBackPressReveal(identifier, pressed: false, controller: controller) }
            return false
        }
        var target = item
        // The menu is opened on the item nearest the place it is given, and a shown item has a new one.
        if hasMultipleOwnedItems(item) || method == .showMenuInPlace {
            guard let matched = await resolvedRevealedPressTarget(for: item, isDrawn: drawn) else {
                if !keepRevealOnFailure { Self.handBackPressReveal(identifier, pressed: false, controller: controller) }
                return false
            }
            target = matched
        }
        guard !Task.isCancelled, drawn, await pressConcealedItemInPlace(target, method: method, allowHostedFallback: !hasMultipleOwnedItems(item), posting: posting) else {
            if !keepRevealOnFailure {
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
    func pressConcealedItemInPlace(
        _ item: MenuBarItem, method: ConcealedItemOpenMethod = .pressInPlace, allowHostedFallback: Bool = true, closing menus: Set<CGWindowID> = [], posting: ClickPosting? = nil
    ) async -> Bool {
        if method == .showMenuInPlace {
            return await InPlaceMenuOpener.showMenu(for: item, pid: resolvedPID(for: item))
        }
        guard beginPress(on: item) else {
            return false
        }
        var snapshot = ClickReactionVerifier.snapshot(for: item)
        snapshot.closingMenuIDs = menus
        let ownPress = await pressItemViaAccessibility(item)
        var pressed = ownPress
        if !pressed, allowHostedFallback {
            pressed = await MenuBarAXQueries.pressHostedItem(sourcePID: resolvedPID(for: item))
        }
        guard pressed else {
            MenuBarItemManager.diagLog.debug(
                "pressInPlace: no press landed for \(item.logString) pid=\(resolvedPID(for: item)) owner=\(item.ownerPID) bounds=\(item.bounds)"
            )
            return false
        }
        posting?.pressLanded = true
        let reaction = await ClickReactionVerifier.verifyAllowingLateOpen(against: snapshot)
        MenuBarItemManager.diagLog.debug(
            "pressInPlace: pressed \(item.logString) via \(ownPress ? "own bar" : "hosted"); reacted=\(reaction.didReact)"
        )
        return reaction.didReact
    }
}
