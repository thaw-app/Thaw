//
//  MenuBarItemManager+ConcealedAttempts.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

nonisolated extension ConcealedItemOpenMethod {
    /// Under Native hiding a menu hangs from its icon, so the menu opened in place shows the item first as well.
    func showsItem(nativeHiding: Bool) -> Bool {
        self != .showMenuInPlace || nativeHiding
    }
}

extension MenuBarItemManager {
    /// Under Native hiding the item is on the bar before it is opened, so it can be clicked as the user would.
    /// Some Electron apps ignore a synthetic click, and others, such as Dropbox, open their window only for one, so it is tried.
    @MainActor
    func clicksForReal(_ item: MenuBarItem) -> Bool {
        host.isNativeHidingActive() && !LearnedOpenMethods.standard.ignoresClick(openMethodIdentity(for: item))
    }

    /// For an item the user just clicked. The posted click carries no modifiers, so a held key, such as one held to
    /// dictate, does not delay it, and a pointer that keeps moving delays it a second at most. A held button does.
    nonisolated func waitToPostRequestedClick() async throws {
        let deadline = ContinuousClock.now + .seconds(1)
        while !hasUserPausedInput(for: Self.inputPauseThreshold, ignoringModifiers: true) {
            if ContinuousClock.now >= deadline, !MouseHelpers.isButtonPressed() { return }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    func clickRevealed(_ item: MenuBarItem, with mouseButton: CGMouseButton, on displayID: CGDirectDisplayID?) async throws -> ClickReactionVerifier.Reaction {
        let isForReal = clicksForReal(item)
        if isForReal { try await waitToPostRequestedClick() }
        // A hidden item keeps the mark of a fold behind macOS's arrow from before, and confirming one that is over takes
        // a slow walk that can fail. The read before the click marks the item again when it is folded now.
        let item = isForReal ? item.replacing(tag: item.tag, isFoldedBehindNativeOverflow: false) : item
        return try await ClickAim.$barDisplay.withValue(displayID) {
            try await click(item: item, with: mouseButton, skipInputPause: isForReal, requireObservedReaction: true, pressFirst: false)
        }
    }

    /// Opens an item macOS draws in the bar with a real click. As for a concealed item, an Electron app that
    /// ignored the click gets the press, unless the click is known to open its item or neither showed anything before.
    @MainActor
    func clickShownItemForReal(_ item: MenuBarItem) async -> MenuBarItemActivationOutcome {
        let identity = openMethodIdentity(for: item)
        let store = LearnedOpenMethods.standard
        let mayIgnoreClick = isElectronItem(item) && store.method(for: identity) != .revealAndClick && !QuietItems.shared.contains(identity)
        let snapshot = ClickReactionVerifier.snapshot(for: item)
        let windowsBefore = ownerWindowIDs(item)
        try? await waitToPostRequestedClick()
        var clickReacted = await (try? click(item: item, with: .left, skipInputPause: true, pressFirst: false))?.didReact
        // A click that failed partway can still have opened the menu, and the press would close it.
        if clickReacted == false || (clickReacted == nil && mayIgnoreClick),
           await reactedLate(item, against: snapshot, windowsBefore: windowsBefore)
        {
            clickReacted = true
            failureLedger.recordSuccess(for: item)
        }
        var pressOpened = false
        let posting = ClickPosting()
        if clickReacted != true, mayIgnoreClick, !Task.isCancelled {
            pressOpened = await pressConcealedItemInPlace(item, allowHostedFallback: !hasMultipleOwnedItems(item), posting: posting)
        }
        if pressOpened { failureLedger.recordSuccess(for: item) }
        if !Task.isCancelled { QuietItems.shared.note(clickReacted: clickReacted, pressReacted: posting.pressLanded ? pressOpened : nil, for: identity) }
        store.noteShownClick(reacted: clickReacted, pressOpened: pressOpened, for: identity)
        store.learn(ClickAttemptPolicy.shownItemLesson(pressReacted: pressOpened ? true : nil, clickReacted: clickReacted), for: identity)
        guard clickReacted != nil || pressOpened else { return .activationFailed }
        return .completed(reactionObserved: clickReacted == true || pressOpened)
    }

    /// A click that was never posted says nothing about the app.
    func noteRealClick(openedBy opened: ConcealedItemOpenMethod, after attempts: [[ConcealedItemOpenMethod]], context: ConcealedOpenContext, identity: OpenMethodIdentity) {
        guard attempts.first == [.revealAndClick], context.otherDisplay == nil, context.posting.wasPosted else { return }
        switch opened {
        case .revealAndClick: LearnedOpenMethods.standard.forgetIgnoredClicks(identity)
        case .pressInPlace: LearnedOpenMethods.standard.recordIgnoredClick(identity)
        case .revealAndPress, .showMenuInPlace: break
        }
    }

    /// A click can arrive before a just shown item takes any, or open something slowly.
    /// Clicked again only for an item known to open something: a second click on a mute button would undo the first.
    @MainActor
    func clickAgain(context: ConcealedOpenContext, windowsBefore: Set<CGWindowID>, panelsBefore: Set<CGWindowID>) async -> ConcealedItemOpenMethod? {
        guard context.posting.wasPosted else {
            MenuBarItemManager.diagLog.debug("clickConcealedItem: the click on \(context.item.logString) was not posted; clicking once more")
            return await runConcealedOpenAttempt([.revealAndClick], context: context, alreadyRevealed: false, keepRevealOnFailure: true)
        }
        let deadline = ContinuousClock.now + ClickReactionVerifier.lateBudget
        while deadline > .now {
            let windows = ownerWindowIDs(context.item)
            // A click that closed a panel puts up no window, and one more would open it again.
            guard windows.isSubset(of: windowsBefore), !ClickAttemptPolicy.closedAWindow(before: panelsBefore, after: windows) else {
                context.controller.scheduleTemporaryItemConcealUnlessHeld(context.item.uniqueIdentifier)
                return .revealAndClick
            }
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return nil }
        }
        guard LearnedOpenMethods.standard.method(for: openMethodIdentity(for: context.item)) == .revealAndClick else { return nil }
        MenuBarItemManager.diagLog.debug("clickConcealedItem: \(context.item.logString) did not react to the click; clicking once more")
        return await runConcealedOpenAttempt([.revealAndClick], context: context, alreadyRevealed: true, keepRevealOnFailure: true)
    }

    /// The owner's panels on screen. A tooltip going away, or a menu of another of its items, is not the click closing something.
    func ownerPanelIDs(_ item: MenuBarItem) -> Set<CGWindowID> {
        let barHeight = tallestMenuBar
        return ownerWindowIDs(item) { window in
            !WindowLevelPredicates.isPopUpMenu(layer: window.layer) && ClickedItemDone.isPanel(layer: window.layer, height: window.bounds.height, barHeight: barHeight, countsOrdinary: true)
        }
    }

    struct ConcealedOpenContext {
        let item: MenuBarItem
        let mouseButton: CGMouseButton
        let otherDisplay: CGDirectDisplayID?
        let controller: any MenuBarSectionControlling
        let posting = ClickPosting()
    }

    /// Whether a real click went out and whether a press reached the app, which an attempt that opened nothing does not say.
    @MainActor
    final class ClickPosting {
        var wasPosted = false
        var pressLanded = false
    }

    /// Runs one open attempt, keeping an active temporary reveal across consecutive reveal-based
    /// attempts so Native App Hiding does not conceal and re-reveal into its write throttle.
    @MainActor
    func runConcealedOpenAttempt(
        _ attempt: [ConcealedItemOpenMethod],
        context: ConcealedOpenContext,
        alreadyRevealed: Bool,
        keepRevealOnFailure: Bool
    ) async -> ConcealedItemOpenMethod? {
        // A menu opened in place needs no room, and neither does an item already on the bar.
        if context.otherDisplay == nil, attempt[0].showsItem(nativeHiding: host.isNativeHidingActive()), !alreadyRevealed {
            await makeRoomForReveal(of: context.item, controller: context.controller)
        }
        return switch attempt[0] {
        case .pressInPlace:
            // AX presses always open on the active menu bar display.
            await revealAndPressConcealedItem(context.item, method: .pressInPlace, on: Bridging.activeMenuBarDisplayID, alreadyRevealed: alreadyRevealed, keepRevealOnFailure: keepRevealOnFailure, posting: context.posting, controller: context.controller) ? .pressInPlace : nil
        case .showMenuInPlace:
            await revealAndPressConcealedItem(context.item, method: .showMenuInPlace, on: Bridging.activeMenuBarDisplayID, alreadyRevealed: alreadyRevealed, keepRevealOnFailure: keepRevealOnFailure, controller: context.controller) ? .showMenuInPlace : nil
        case .revealAndPress, .revealAndClick:
            await revealInPlaceAndClick(item: context.item, with: context.mouseButton, on: context.otherDisplay, trying: attempt, alreadyRevealed: alreadyRevealed, keepRevealOnFailure: keepRevealOnFailure, posting: context.posting, controller: context.controller)
        }
    }
}
