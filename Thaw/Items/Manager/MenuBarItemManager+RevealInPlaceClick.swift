//
//  MenuBarItemManager+RevealInPlaceClick.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import CoreGraphics
import MenuBarModel
import ThawAXProvider

extension MenuBarItemManager {
    /// Reveals item at its own menu bar position, tries the methods of one attempt there in turn,
    /// then schedules the re-conceal. Returns the method the owner was seen reacting to.
    ///
    /// Reveal and press presses the element drawn at the item's spot; reveal and click clicks it
    /// for real, without that press first. No move, so it works for items the move path cannot
    /// seat. It is also the only way to right-click: AXPress opens the default action, not the
    /// secondary menu. The real click aims at displayID's bar, or at the pointer's when it is nil.
    /// When nothing opens, the item is concealed again unless keepRevealed: the next method shows it too.
    /// An item the method before left shown (alreadyRevealed) is not revealed again: a second reveal of
    /// the same item undoes the kit's scheduled conceal.
    func revealInPlaceAndClick(
        item: MenuBarItem,
        with mouseButton: CGMouseButton,
        on displayID: CGDirectDisplayID?,
        trying methods: [ConcealedItemOpenMethod],
        controller: any MenuBarSectionControlling,
        alreadyRevealed: Bool = false,
        keepRevealed: Bool = false
    ) async -> ConcealedItemOpenMethod? {
        let identifier = item.uniqueIdentifier
        if !alreadyRevealed {
            await seatBeforeReveal(item)
            controller.revealItemTemporarily(identifier)
            // The runtime drops a reveal that undoes a recent conceal as a flap; this one answers a click.
            controller.refresh(forceRestrictionPulse: false, forceReapply: true)
        }

        // Same settle the prewarm uses so the AX bounds are valid. Not gated on
        // isWindowOnScreen: macOS 27 status items carry synthetic window IDs.
        await eventSleep(for: Constants.MenuBarTuning.thawBarRevealSettle)
        await waitForRevealedItem(item, on: displayID, methods: methods)

        // Only the drawn-element press needs the frame now; the real click re-reads it. Without a fresh
        // item that is surely this one (ClickBoundsRead.pressTarget), nothing is pressed.
        var pressTarget: MenuBarItem?
        if methods.contains(.revealAndPress), let fresh = await ClickBoundsRead.ownApp(of: item) {
            pressTarget = ClickBoundsRead.pressTarget(for: item, among: fresh)
        }

        var opened: ConcealedItemOpenMethod?
        if methods.contains(.revealAndPress), mouseButton == .left, let pressTarget, beginPress(on: pressTarget),
           await MenuBarItemDirectPresser.press(item: pressTarget)?.didReact == true
        {
            MenuBarItemManager.diagLog.debug("Opened \(item.logString) without synthesizing events")
            failureLedger.recordSuccess(for: pressTarget)
            opened = .revealAndPress
        } else if methods.contains(.revealAndClick) {
            // A click on another display's bar makes it active; the repair pass must not read that as a topology change.
            if displayID != nil {
                barSettling.note(.thawPressFlipsDisplay)
            }
            do {
                let reaction = try await ClickAim.$barDisplay.withValue(displayID) {
                    try await click(item: pressTarget ?? item, with: mouseButton, requireObservedReaction: true, pressFirst: false)
                }
                opened = reaction.didReact ? .revealAndClick : nil
            } catch {
                MenuBarItemManager.diagLog.error(
                    "revealInPlaceAndClick: click failed for \(item.logString): \(error)"
                )
            }
        }
        guard opened != nil else {
            // Nothing opened, so nothing to wait for. The next method starts from a concealed item,
            // unless it shows the item too; then it stays shown.
            if !keepRevealed {
                controller.concealTemporarilyRevealedItemUnlessHeld(identifier)
            }
            return nil
        }

        // Let the opened menu settle before scheduling the re-conceal.
        await eventSleep(for: Constants.MenuBarTuning.thawBarPostClickSettle)
        controller.scheduleTemporaryItemConcealUnlessHeld(identifier)
        return opened
    }

    /// Waits for the bar to draw a revealed item. Native hiding can
    /// take most of a second to show the item, and a click before the bar draws it finds no bounds.
    /// The press needs an element to press, the click only the drawn item. With the bar slid off
    /// screen the item never reaches Accessibility, so there is nothing to wait for. The attempts go
    /// on either way: the click reads the bounds itself and fails plainly.
    private func waitForRevealedItem(_ item: MenuBarItem, on displayID: CGDirectDisplayID?, methods: [ConcealedItemOpenMethod]) async {
        // The bar the click aims at: the one given, else the pointer's, else the active one.
        let barDisplay = displayID ?? ClickAim.pointerBarDisplay() ?? Bridging.activeMenuBarDisplayID
        guard MenuBarItemImageCache.isMenuBarOnScreen(displayID: barDisplay) else { return }
        let drawn = await MenuBarAXQueries.waitForDrawnStatusItem(
            pid: resolvedPID(for: item),
            timeout: Constants.MenuBarTuning.thawBarRevealAXWait,
            displayID: barDisplay,
            pressable: methods.contains(.revealAndPress)
        )
        if !drawn {
            MenuBarItemManager.diagLog.debug("revealInPlaceAndClick: \(item.logString) not drawn within the wait; trying anyway")
        }
    }
}
