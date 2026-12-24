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
    /// A click can arrive before a just shown item takes any.
    /// Only for an item known to open something: a second click on a mute button would undo the first.
    @MainActor
    func clickAgain(context: ConcealedOpenContext, windowsBefore: Set<CGWindowID>, panelsBefore: Set<CGWindowID>) async -> ConcealedItemOpenMethod? {
        guard LearnedOpenMethods.standard.method(for: openMethodIdentity(for: context.item)) == .revealAndClick else { return nil }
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
            await revealAndPressConcealedItem(context.item, method: .pressInPlace, on: Bridging.activeMenuBarDisplayID, alreadyRevealed: alreadyRevealed, keepRevealOnFailure: keepRevealOnFailure, controller: context.controller) ? .pressInPlace : nil
        case .showMenuInPlace:
            await revealAndPressConcealedItem(context.item, method: .showMenuInPlace, on: Bridging.activeMenuBarDisplayID, alreadyRevealed: alreadyRevealed, keepRevealOnFailure: keepRevealOnFailure, controller: context.controller) ? .showMenuInPlace : nil
        case .revealAndPress, .revealAndClick:
            await revealInPlaceAndClick(item: context.item, with: context.mouseButton, on: context.otherDisplay, trying: attempt, alreadyRevealed: alreadyRevealed, keepRevealOnFailure: keepRevealOnFailure, controller: context.controller)
        }
    }
}
