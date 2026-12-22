//
//  MenuBarItemImageCache+WarrantedRecapture.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension MenuBarItemImageCache {
    /// The guarded door into a capture: runs one only when something on screen
    /// would use the result and the bar is quiet enough to trust.
    ///
    /// Two things disqualify a capture. Nothing visible consumes item images,
    /// in which case the screenshot cost buys nothing (waived by
    /// allowBackgroundCapture, used to keep a warm snapshot ready for the
    /// layout pane). Or the bar was just rearranged, in which case the pixels
    /// are mid-slide (waived by skipRecentMoveCheck, and only by callers that
    /// caused the move and waited for it).
    ///
    /// Pass nav when the caller already read navigation state, to avoid a
    /// redundant hop to the main actor.
    func recaptureIfWarranted(
        sections: [MenuBarSection.Name],
        skipRecentMoveCheck: Bool = false,
        allowBackgroundCapture: Bool = false,
        nav: NavigationStateSnapshot? = nil
    ) async {
        guard let appState else {
            MenuBarItemImageCache.diagLog.debug("recaptureIfWarranted: appState is nil, skipping")
            return
        }

        // Use provided snapshot or construct one in a single MainActor hop
        let navSnapshot: NavigationStateSnapshot = if let nav {
            nav
        } else {
            await MainActor.run {
                makeNavigationStateSnapshot()
            }
        }

        if !allowBackgroundCapture {
            let hasVisibleConsumer = hasVisibleCaptureConsumer(nav: navSnapshot)

            guard hasVisibleConsumer else {
                // This is the normal path when ThawBar/search/settings are not visible, not an error
                return
            }
        }

        // A capture is actually about to happen, so this is a real consumer
        // (visible now, or the settings pane prewarming after first open).
        // Make sure the deferred disk load has run before merging fresh
        // captures on top of it.
        await MainActor.run {
            loadFromDiskIfNeeded()
        }

        if !skipRecentMoveCheck {
            guard moveActivity?.occurred(within: .seconds(1)) != true else {
                MenuBarItemImageCache.diagLog.debug(
                    "Skipping item image cache due to recent item movement"
                )
                return
            }

            // Skip updates during layout reset to prevent stale cache between passes
            if appState.itemManager.isResettingLayout {
                MenuBarItemImageCache.diagLog.debug(
                    "Skipping item image cache because layout reset is in progress"
                )
                return
            }
        }

        MenuBarItemImageCache.diagLog.debug("recaptureIfWarranted: proceeding with cache update for \(sections.count) sections (thawBar=\(navSnapshot.isThawBarPresented), search=\(navSnapshot.isSearchPresented), background=\(allowBackgroundCapture))")
        await recaptureNow(sections: sections, ignoreRecentMove: skipRecentMoveCheck)
    }

    /// Reads what is on screen and recaptures whatever it needs.
    ///
    /// The zero-argument form the observers and the setup path use: it works
    /// out the sections itself instead of being told. ThawBar gets the
    /// recent-move check waived because the panel is opened by the user, not by
    /// a reorder, so its content should appear immediately.
    @MainActor
    func recaptureIfWarranted(nav: NavigationStateSnapshot? = nil) async {
        guard let appState else {
            return
        }

        // Use provided snapshot or construct one in a single MainActor hop
        let navSnapshot: NavigationStateSnapshot = if let nav {
            nav
        } else {
            await MainActor.run {
                makeNavigationStateSnapshot()
            }
        }

        let thawBarSection: MenuBarSection.Name? = navSnapshot.isThawBarPresented
            ? appState.menuBarManager.thawBarPanelIfCreated?.currentSection
            : nil

        await recaptureIfWarranted(
            sections: navSnapshot.liveCaptureScope.sections(thawBarSection: thawBarSection),
            skipRecentMoveCheck: navSnapshot.isThawBarPresented,
            nav: navSnapshot
        )
    }

    /// Forces an immediate capture for the visible layout/search/ThawBar consumer
    /// after a deliberate reorder has settled.
    ///
    /// The periodic live-refresh loop honors a recent-move guard (it skips ticks
    /// within ~2 s of a move) and the capture-invalidation key ignores position,
    /// so a pure reorder leaves the layout UI showing the pre-reorder screenshot
    /// until the next nav change. The reorder caller invokes this once the bar
    /// has re-sorted, so skipRecentMoveCheck is safe here. The visible-consumer
    /// guard inside recaptureIfWarranted(sections:skipRecentMoveCheck:allowBackgroundCapture:nav:)
    /// keeps this free when no capture consumer is on screen.
    @MainActor
    func refreshAfterReorder() async {
        guard let appState else {
            return
        }
        let navSnapshot = makeNavigationStateSnapshot()

        let thawBarSection: MenuBarSection.Name? = navSnapshot.isThawBarPresented
            ? appState.menuBarManager.thawBarPanelIfCreated?.currentSection
            : nil
        let sectionsNeedingDisplay = navSnapshot.liveCaptureScope.sections(thawBarSection: thawBarSection)

        guard !sectionsNeedingDisplay.isEmpty else {
            return
        }

        // AX order verifies before MenuBarAgent finishes compositing the moved
        // glyphs; capturing immediately would store a mid-slide frame. One
        // short render settle mirrors the prewarm paths.
        try? await Task.sleep(for: Constants.MenuBarTuning.layoutPrewarmRenderSettle)

        await recaptureIfWarranted(
            sections: sectionsNeedingDisplay,
            skipRecentMoveCheck: true,
            nav: navSnapshot
        )
    }
}
