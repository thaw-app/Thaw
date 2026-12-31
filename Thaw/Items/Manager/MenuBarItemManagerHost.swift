//
//  MenuBarItemManagerHost.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel

extension MenuBarItemManager {
    /// What the item manager asks of the app around it, handed over as closures
    /// so the manager can run, and be tested, without AppState behind it.
    struct Host {
        /// A closure, since MenuBarManager swaps its inert controller for the
        /// real one once hiding starts. Nil before setup and once the app is gone.
        var sectionController: () -> (any MenuBarSectionControlling)? = { nil }

        /// Whether the user is ⌘-dragging a menu bar item right now.
        var isUserDraggingItem: () -> Bool = { false }

        /// Whether the window is one of Thaw's own spacers or group folders, which AppKit places.
        var ownsWindow: (CGWindowID) -> Bool = { _ in false }

        /// Tells the Layout editor that a drag under Manual arrangement changed an item's section.
        var noteManualSectionChange: () -> Void = { /* Nothing until the app sets it. */ }

        /// Relaunches the app, for when macOS refuses this process the menu bar's items.
        var restartApp: () -> Void = { /* Nothing until the app sets it. */ }

        /// Stops and restarts Thaw's own event taps around a move, so they don't act on its events.
        var pauseInput: () -> Void = { /* Nothing until the app sets it. */ }
        var resumeInput: () -> Void = { /* Nothing until the app sets it. */ }

        /// Re-reads where the items sit, for hit testing, after a repair moved them.
        var refreshItemBoundsLookup: () -> Void = { /* Nothing until the app sets it. */ }

        /// The items among these whose picture on the bar is blank right now.
        var itemsRenderingBlank: ([MenuBarItem], CGDirectDisplayID) async -> Set<MenuBarItemTag> = { _, _ in [] }

        /// Retakes item pictures once an order change has settled, when something is showing them.
        var refreshImagesAfterReorder: () async -> Void = { /* Nothing until the app sets it. */ }

        /// Retakes every section's pictures if any are missing or stale, as Layout comes on screen.
        var recaptureImagesIfWarranted: () async -> Void = { /* Nothing until the app sets it. */ }

        /// Assigns items to a section, answering why when the assignment is refused. Nil while nothing
        /// can assign, so an assignment that never ran is not taken for one that was accepted.
        var setSection: ((MenuBarSection.Name, [MenuBarItem]) -> MenuBarGroupMoveRefusal?)?

        /// The window number of a section's control item, or nil while it has no window.
        var controlItemWindowNumber: (MenuBarSection.Name) -> Int? = { _ in nil }

        /// Restores a control item's re-publish budget once its window has a seat.
        var markControlItemSeated: (MenuBarSection.Name) -> Void = { _ in /* Nothing until the app sets it. */ }

        /// Re-registers a control item that has no seat, answering whether it did.
        var republishControlItemIfUnseated: (MenuBarSection.Name) -> Bool = { _ in false }

        /// Makes MenuBarAgent read the position table again, answering whether a nudge was armed.
        var requestAgentPositionRefresh: () -> Bool = { false }

        var isNativeHidingActive: () -> Bool = { false }
        /// The app an item's process belongs to, counting a helper inside an app as that app.
        var appPath: @MainActor (MenuBarItem) -> String? = { SharedSwitchReveals.outermostAppPath(of: $0) }

        /// The apps Native hiding has switched off, which publish no items on purpose.
        var nativeHiddenBundleIDs: () -> Set<String> = { [] }

        /// The apps Native hiding switched back on for the reveal in progress.
        var appsSwitchedOnForReveal: () -> Set<String> = { [] }

        /// Tells Native hiding a reveal is about to switch its apps back on.
        var noteRevealStarting: (_ alreadyRevealed: Bool) -> Void = { _ in /* Nothing until the app sets it. */ }

        /// The groups the user has made, which are moved and hidden as one.
        var groupSet: () -> MenuBarItemGroupSet = { .empty }

        /// Applies the active profile once the bar has settled, when it is not the one in place.
        /// It waits for an apply it starts, so applying the saved layout can't race it.
        var settleActiveProfile: (_ reason: String) async -> Void = { _ in /* Nothing until the app sets it. */ }

        /// The item pictures, nil once the app is gone.
        var imageCache: () -> MenuBarItemImageCache? = { nil }

        /// Whether concealed items may be shown to photograph them.
        var mayPhotographConcealedItems: () -> Bool = { false }

        /// Photographs these items while the bar draws them, answering with a log line and how many it got.
        var photographDrawnItems: (Set<String>) async -> (line: String, captured: Int) = { _ in ("", 0) }

        /// Drops the layout edits that could be undone, once they would write an old layout back.
        var forgetLayoutHistory: () -> Void = { /* Nothing until the app sets it. */ }

        /// Drops the running swap, once a reset has reassigned every item.
        var clearSwapState: () -> Void = { /* Nothing until the app sets it. */ }

        /// The items Layout lists for a section, counting stand-ins and items overflow conceals.
        var itemsShownInLayout: (MenuBarSection.Name) -> [MenuBarItem] = { _ in [] }

        var hasAccessibilityPermission: () -> Bool = { false }

        /// The apps among these that the user switched off in System Settings.
        var appsUserSwitchedOff: (Set<String>) -> Set<String> = { _ in [] }

        /// The apps Native hiding can't switch off, or leaves alone.
        var appsNativeHidingLeavesShown: () -> Set<String> = { [] }

        /// Whether a setting keeps the hidden items shown on this display.
        var alwaysShowsHiddenItems: () -> Bool = { false }

        /// The Visible control item's state, for the log.
        var visibleControlState: () -> String? = { nil }
    }

    var sectionController: (any MenuBarSectionControlling)? { host.sectionController() }
}
