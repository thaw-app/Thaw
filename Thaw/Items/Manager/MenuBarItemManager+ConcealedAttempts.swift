//
//  MenuBarItemManager+ConcealedAttempts.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

extension MenuBarItemManager {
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
        if context.otherDisplay == nil, attempt[0] != .showMenuInPlace, !alreadyRevealed {
            await makeRoomForReveal(of: context.item, controller: context.controller)
        }
        return switch attempt[0] {
        case .pressInPlace:
            // AX presses always open on the active menu bar display.
            await revealAndPressConcealedItem(context.item, method: .pressInPlace, on: Bridging.activeMenuBarDisplayID, alreadyRevealed: alreadyRevealed, keepRevealOnFailure: keepRevealOnFailure, controller: context.controller) ? .pressInPlace : nil
        case .showMenuInPlace:
            await revealAndPressConcealedItem(context.item, method: .showMenuInPlace, on: Bridging.activeMenuBarDisplayID, controller: context.controller) ? .showMenuInPlace : nil
        case .revealAndPress, .revealAndClick:
            await revealInPlaceAndClick(item: context.item, with: context.mouseButton, on: context.otherDisplay, trying: attempt, alreadyRevealed: alreadyRevealed, keepRevealOnFailure: keepRevealOnFailure, controller: context.controller)
        }
    }
}
