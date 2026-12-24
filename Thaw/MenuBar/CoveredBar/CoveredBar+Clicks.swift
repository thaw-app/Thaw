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
    }

    /// The items that made room come back before another one is opened.
    func willOpen() async -> Opening? {
        let previous = task
        previous?.cancel()
        task = nil
        guard let cover else { return nil }
        await previous?.value
        guard self.cover === cover else { return nil }
        // Until the item is there, a press on the still would land on whatever is beneath it.
        cover.claim()
        await returnEverything()
        return Opening(cover: cover)
    }

    /// Called once the item is on the bar: only from here on do presses reach what is beneath the covers.
    func willPress() async {
        guard let cover, cover.isHandedOver else { return }
        cover.lift()
        // The covers let clicks through only once the window server has heard of it.
        try? await Task.sleep(for: .milliseconds(60))
    }

    /// `handed` is what willOpen returned: a slow item can finish after the Thaw Bar was opened again.
    func didOpen(under handed: Opening?) {
        guard let cover, cover === handed?.cover else { return resumeIfIdle() }
        replaceTask { covered in
            let isValid = { covered.mayStay(cover) }
            if await cover.waitForItems(for: Self.clickLimit, while: isValid) { covered.manager.overflowItemsAreDrawn() }
            await cover.waitForSlide(while: isValid)
            guard !Task.isCancelled else { return }
            covered.uncover()
            await covered.resumePictures()
        }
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
    }
}
