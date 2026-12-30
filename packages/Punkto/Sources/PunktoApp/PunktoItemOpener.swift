//
//  PunktoItemOpener.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel

/// Opens one hidden item from the Punkto Bar as Thaw does: shows it in place, presses it once drawn and
/// hides it after its menu; other hidden apps stay hidden. The live Environment is in PunktoItemOpener+Live.swift.
final class PunktoItemOpener {
    struct Environment {
        /// Full: shows one item for a moment, and hides it again at once.
        var reveal: (String) -> Void
        var conceal: (String) -> Void
        /// Full: hides it again once its menu closes.
        /// Native: switches one app back on, and off again. Switching on throws when the app list
        /// can't be written.
        var switchOn: (String) throws -> Void
        var switchOff: (String) -> Void
        /// The process an app's item belongs to, or 0 when none runs.
        var pid: (_ bundleID: String, _ item: MenuBarItem?) async -> pid_t
        /// Takes a look at the open menus, so a menu the press opens reads as new.
        var noteOpenMenus: () async -> Void
        var waitUntilDrawn: (pid_t, Duration) async -> Bool
        /// Native: the app's first item, read once the bar draws it.
        var findItem: (String) async -> MenuBarItem?
        /// Presses the item, or with secondary opens its right-click menu. Returns whether it landed.
        var press: (_ item: MenuBarItem?, _ pid: pid_t, _ secondary: Bool) async -> Bool
        /// Native: returns once the menu the press opened has closed.
        var waitForMenuToClose: (_ item: MenuBarItem?, _ pid: pid_t) async -> Void
        var sleep: (Duration) async -> Void
    }

    /// The bar takes a moment to draw an item that was just shown.
    static let revealSettle = Duration.milliseconds(400)
    /// How long a shown item may take to be drawn and reach Accessibility, as in Thaw.
    static let drawnWait = Duration.milliseconds(1500)
    /// macOS rebuilds the bar when an app is switched back on, which takes longer.
    static let nativeDrawnWait = Duration.seconds(3)
    /// Lets the menu open before anything waits for it to close.
    static let postPressSettle = Duration.milliseconds(150)

    private let environment: Environment
    private var opening: Task<Bool, Never>?

    init(environment: Environment) {
        self.environment = environment
    }

    /// Opens the entry's item, with secondary its right-click menu. Returns whether a press landed.
    /// An item that isn't drawn is never pressed: that leaves the bar stuck on screen.
    /// One open at a time, from the Punkto Bar or a link: the one before ends and hides its item first.
    func open(_ entry: PunktoHiddenItem, secondary: Bool = false) async -> Bool {
        let previous = opening
        previous?.cancel()
        let task = Task {
            _ = await previous?.value
            guard !Task.isCancelled else { return false }
            return await openAlone(entry, secondary: secondary)
        }
        opening = task
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }

    /// Tries each press until one lands, and gives the app time to open its menu before it is hidden again.
    /// A slow app can open it after Accessibility gave up on the press, and a second press would close it.
    static func press(trying presses: [() async -> Bool], reacts: () async -> Bool) async -> Bool {
        for press in presses {
            guard !Task.isCancelled else { return false }
            let landed = await press()
            let reacted = await reacts()
            if landed || reacted { return true }
        }
        return false
    }

    private func openAlone(_ entry: PunktoHiddenItem, secondary: Bool) async -> Bool {
        switch entry.method {
        case .full:
            // Full's stand-ins have no item on the bar to show.
            guard let item = entry.item, !PunktoHider.isStandIn(item.uniqueIdentifier) else { return false }
            return await openShown(item, bundleID: entry.bundleID, secondary: secondary)
        case .native:
            return await openSwitchedOn(entry.bundleID, secondary: secondary)
        }
    }

    /// Full: the kit shows the one item, and hides it as soon as its menu closes, or at once when
    /// nothing was pressed. The kit's own timed conceal would wait out Thaw's 15 s setting.
    private func openShown(_ item: MenuBarItem, bundleID: String, secondary: Bool) async -> Bool {
        let identifier = item.uniqueIdentifier
        let pid = await environment.pid(bundleID, item)
        guard pid > 0 else { return false }
        await environment.noteOpenMenus()
        environment.reveal(identifier)
        defer { environment.conceal(identifier) }
        await environment.sleep(Self.revealSettle)
        guard !Task.isCancelled, await environment.waitUntilDrawn(pid, Self.drawnWait), !Task.isCancelled,
              await environment.press(item, pid, secondary)
        else { return false }
        await environment.sleep(Self.postPressSettle)
        await environment.waitForMenuToClose(item, pid)
        return true
    }

    /// Native: the app is switched back on alone, and off again after its menu. It goes off again
    /// on every way out, failure and cancellation too, so an open never leaves it shown.
    private func openSwitchedOn(_ bundleID: String, secondary: Bool) async -> Bool {
        let pid = await environment.pid(bundleID, nil)
        guard pid > 0 else { return false }
        await environment.noteOpenMenus()
        defer { environment.switchOff(bundleID) }
        do {
            try environment.switchOn(bundleID)
        } catch {
            PunktoModel.log.error("opening \(bundleID, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return false
        }
        await environment.sleep(Self.revealSettle)
        guard !Task.isCancelled else { return false }
        let isDrawn = await environment.waitUntilDrawn(pid, Self.nativeDrawnWait)
        guard !Task.isCancelled else { return false }
        guard isDrawn else {
            PunktoModel.log.error("opening \(bundleID, privacy: .public): switched on, but the bar didn't draw it")
            return false
        }
        let item = await environment.findItem(bundleID)
        guard !Task.isCancelled else { return false }
        guard await environment.press(item, pid, secondary) else {
            PunktoModel.log.error("opening \(bundleID, privacy: .public): drawn, but the press didn't land; item found: \(item != nil, privacy: .public)")
            return false
        }
        await environment.sleep(Self.postPressSettle)
        await environment.waitForMenuToClose(item, pid)
        return true
    }
}
