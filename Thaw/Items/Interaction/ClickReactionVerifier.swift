//
//  ClickReactionVerifier.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import ThawConcurrency

// MARK: - ClickReactionVerifier

/// Watches for evidence that an owner actually did something after we
/// clicked one of its menu bar items.
///
/// A delivered post proves nothing: a wedged app still drains the queue. Only
/// a verified reaction may clear an unresponsive mark, or a dead owner is
/// re-forgiven on every click and reruns the full retry loop.
///
/// Evidence is a new owner window (menu, popover, panel), the item's own
/// window resizing or vanishing, or the owner's menus closing on a second click.
/// No evidence is not failure (a mute toggle flips a glyph invisibly), so an
/// unverified click never earns a mark.
nonisolated enum ClickReactionVerifier {
    // MARK: Reaction and Snapshot

    /// What the owner was observed to do.
    enum Reaction: Equatable {
        /// The owner put a new window on screen. The associated window is
        /// the best candidate for the interface the click opened.
        case openedInterface(CGWindowID)

        /// A second click dismissed the menu the first click opened.
        case closedMenu

        /// The item's own window changed size or left the screen.
        case itemChanged

        /// Nothing observable happened. Not proof of failure, see the
        /// type's discussion.
        case unobserved

        /// Whether the owner was seen doing anything at all.
        var didReact: Bool {
            self != .unobserved
        }
    }

    /// The observable state of the world immediately before a click.
    struct Snapshot {
        /// Every process that could plausibly own the reaction.
        ///
        /// Owner and source both count, since helper-hosted items are common.
        let pids: Set<pid_t>

        /// The item's own window.
        let itemWindowID: CGWindowID

        /// The item's bounds before the click.
        let itemBounds: CGRect

        /// Whether the item's window was on screen before the click. A
        /// concealed item's synthetic window never is, so its absence proves nothing.
        let itemWindowWasOnScreen: Bool

        /// Every on-screen window at snapshot time, so a window that was
        /// already open is not mistaken for one the click opened.
        let onScreenWindowIDs: Set<CGWindowID>

        /// Only a deliberate close watches for a disappearing menu.
        var closingMenuIDs: Set<CGWindowID> = []
    }

    // MARK: Tuning

    /// How long to wait for a reaction. Real menus open well inside this; it
    /// only elapses when nothing happens, and bounds a wedged owner.
    private static let budget = Duration.milliseconds(250)

    /// The extra wait an in-place press gets before it counts as a miss: some
    /// apps build their menu slowly, and falling back would open it twice.
    static let lateBudget = Duration.milliseconds(600)

    /// How often to look while waiting.
    private static let pollInterval = Duration.milliseconds(20)

    /// How much the item's own window has to change before it counts.
    ///
    /// Sub-point differences are rounding in the window server's bounds,
    /// not a redraw.
    private static let boundsEpsilon: CGFloat = 1

    // MARK: Observing

    /// Captures the state a reaction will be measured against.
    ///
    /// Must be called before the click is posted.
    /// alsoWatching adds the process a press found the item's element in, which can be newer than the cached ones.
    static func snapshot(for item: MenuBarItem, alsoWatching elementPID: pid_t = 0) -> Snapshot {
        Snapshot(
            pids: elementPID > 0 ? item.reactionPIDs.union([elementPID]) : item.reactionPIDs,
            itemWindowID: item.windowID,
            itemBounds: item.bounds,
            itemWindowWasOnScreen: Bridging.isWindowOnScreen(item.windowID),
            onScreenWindowIDs: Set(Bridging.getWindowList(option: .onScreen))
        )
    }

    /// Waits for the owner to react, returning as soon as it does.
    ///
    /// Call after the click is posted and the cursor restored, so the caller's
    /// own overlay work has settled and the signal is the owner's.
    static func verify(against snapshot: Snapshot, budget: Duration = budget) async -> Reaction {
        // Cancellation says nothing about the owner.
        let reaction = try? await poll(every: pollInterval, deadline: .now + budget) { observe(snapshot) }
        return reaction ?? .unobserved
    }

    /// verify(against:), then a further lateBudget for a menu that opens late.
    static func verifyAllowingLateOpen(against snapshot: Snapshot) async -> Reaction {
        let reaction = await verify(against: snapshot)
        guard !reaction.didReact else { return reaction }
        return await verify(against: snapshot, budget: lateBudget)
    }

    /// One look at the world. Returns nil when it is still too early to
    /// say, and a reaction once there is something to report.
    private static func observe(_ snapshot: Snapshot) -> Reaction? {
        observe(snapshot, onScreen: Bridging.getWindowList(option: .onScreen))
    }

    /// Report a replacement window even if the same press dismissed the previous menu.
    static func observe(
        _ snapshot: Snapshot,
        onScreen windowIDs: [CGWindowID],
        describe: ([CGWindowID]) -> [WindowInfo] = WindowInfo.createWindows(from:)
    ) -> Reaction? {
        let newWindowIDs = windowIDs.filter { !snapshot.onScreenWindowIDs.contains($0) }

        if !newWindowIDs.isEmpty {
            let candidates = describe(newWindowIDs)
            if let window = interfaceWindow(among: candidates, ownedBy: snapshot.pids) {
                return .openedInterface(window.windowID)
            }
        }

        // A submenu can disappear between choosing the menus and taking the press snapshot.
        // At least one must still be visible at the press, then all must be gone.
        // An empty window list can mean the read failed.
        if !windowIDs.isEmpty,
           !snapshot.closingMenuIDs.isDisjoint(with: snapshot.onScreenWindowIDs),
           snapshot.closingMenuIDs.isDisjoint(with: windowIDs)
        {
            return .closedMenu
        }

        if itemChanged(snapshot) {
            return .itemChanged
        }

        return nil
    }

    // MARK: Decisions

    /// Picks the window that best represents what the click opened. Split out
    /// from observe(_:) so it is testable without a window server.
    ///
    /// - Parameters:
    ///   - candidates: Windows that were not on screen at snapshot time.
    ///   - pids: The processes whose windows count as a reaction.
    static func interfaceWindow(
        among candidates: [WindowInfo],
        ownedBy pids: Set<pid_t>
    ) -> WindowInfo? {
        let owned = candidates.filter { pids.contains($0.ownerPID) }
        guard !owned.isEmpty else {
            return nil
        }
        // Prefer a menu-level window; any other new owner window still counts.
        return owned.first(where: \.isMenuRelated) ?? owned.first
    }

    /// Whether an item's own window changed in a way only the owner could
    /// have caused.
    ///
    /// Only size is compared; the origin moves whenever the bar reflows.
    ///
    /// - Parameters:
    ///   - before: The item's bounds at snapshot time.
    ///   - after: The item's bounds now, or nil if its window is gone.
    static func itemChanged(from before: CGRect, to after: CGRect?) -> Bool {
        guard let after else {
            // The window is gone. Either the owner removed the item or it
            // was replaced, both are the owner acting.
            return true
        }
        return abs(after.width - before.width) > boundsEpsilon ||
            abs(after.height - before.height) > boundsEpsilon
    }

    private static func itemChanged(_ snapshot: Snapshot) -> Bool {
        // Nothing to compare against: only a new window can show a reaction.
        guard snapshot.itemWindowWasOnScreen else {
            return false
        }
        guard Bridging.isWindowOnScreen(snapshot.itemWindowID) else {
            return true
        }
        return itemChanged(from: snapshot.itemBounds, to: Bridging.getWindowBounds(for: snapshot.itemWindowID))
    }
}

nonisolated extension MenuBarItem {
    /// Every process that could own a reaction to this item: its owner and,
    /// for helper-hosted items, the source.
    var reactionPIDs: Set<pid_t> {
        Set([ownerPID, sourcePID].compactMap(\.self))
    }
}

extension MenuBarItemManager {
    /// The processes whose open menu keeps the item shown: hiding it would hide the items that share its switch.
    func menuPIDs(keepingShown item: MenuBarItem) -> Set<pid_t> {
        itemsSharingSwitch(with: item).reduce(into: item.reactionPIDs) { $0.formUnion($1.reactionPIDs) }
    }
}
