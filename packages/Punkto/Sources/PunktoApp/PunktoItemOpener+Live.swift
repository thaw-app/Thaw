//
//  PunktoItemOpener+Live.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PunktoEngine
import ThawAXProvider

/// The opener's steps on a real Mac. Presses go through Accessibility only: Punkto's copy of the
/// engine has no synthetic click.
extension PunktoItemOpener.Environment {
    /// How long Native keeps an app on for a menu that seems never to close.
    static let menuWatchLimit = Duration.seconds(300)
    static let menuPollInterval = Duration.milliseconds(250)

    static func live(full: PunktoHider, native: PunktoNativeHider) -> Self {
        let controller = full.sectionController
        let context = full.sectionContext
        return Self(
            reveal: { identifier in
                full.showForOpening(identifier)
                controller.revealItemTemporarily(identifier)
                // The kit drops a reveal that undoes a recent conceal as a flap; this one answers a click.
                controller.refresh(forceReapply: true)
            },
            conceal: { identifier in
                controller.concealTemporarilyRevealedItem(identifier)
                full.endOpening(identifier)
            },
            switchOn: { try native.showForOpening($0) },
            switchOff: { native.endOpening($0) },
            pid: pid(of:item:),
            noteOpenMenus: { _ = await context.isAnyMenuBarItemMenuOpen() },
            waitUntilDrawn: { await MenuBarAXQueries.waitForDrawnStatusItem(pid: $0, timeout: $1) },
            findItem: { bundleID in
                // Read the bar again: the app's items weren't on it while it was switched off.
                await context.requestCacheWalk()
                return context.items
                    .filter { PunktoHider.hidesWithApp($0) && PunktoHider.bundleID(of: $0) == bundleID }
                    .min { $0.bounds.minX < $1.bounds.minX }
            },
            press: press(_:pid:secondary:),
            waitForMenuToClose: { item, _ in
                let start = ContinuousClock.now
                while !Task.isCancelled, start.duration(to: .now) < menuWatchLimit {
                    let isOpen = if let item {
                        await context.isMenuOpen(forItem: item.uniqueIdentifier)
                    } else {
                        await context.isAnyMenuBarItemMenuOpen()
                    }
                    guard isOpen else { return }
                    try? await Task.sleep(for: menuPollInterval)
                }
            },
            sleep: { try? await Task.sleep(for: $0) }
        )
    }

    /// The item's own process, else the app's. An item the kit lists without an owner still names its bundle.
    private static func pid(of bundleID: String, item: MenuBarItem?) async -> pid_t {
        if let item {
            let pid = item.sourcePID ?? item.ownerPID
            if pid > 0 { return pid }
        }
        let copies = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).filter { !$0.isTerminated }
        return await PunktoItemOwner.pid(ofBundleID: bundleID, among: copies) ?? 0
    }

    /// Aims at the item's live frame. With no item the target matches nothing, which is still
    /// unambiguous for an app with one item; the hosted press covers items MenuBarAgent draws.
    private static func press(_ item: MenuBarItem?, pid: pid_t, secondary: Bool) async -> Bool {
        let target = item.map { (Bridging.getWindowBounds(for: $0.windowID) ?? $0.bounds).center } ?? .zero
        let reaction = PunktoPressReaction(item: item, pid: pid)
        let presses: [() async -> Bool] = secondary
            ? [{ await MenuBarAXQueries.showStatusItemMenu(pid: pid, target: target) }]
            : [
                { await MenuBarAXQueries.pressStatusItem(pid: pid, target: target) },
                { await MenuBarAXQueries.pressHostedItem(sourcePID: pid) },
            ]
        return await PunktoItemOpener.press(trying: presses, reacts: reaction.wait)
    }
}
