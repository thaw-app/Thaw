//
//  MenuBarItemImageCache+Recapture.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import Cocoa
import MenuBarModel
import ThawCapture

extension MenuBarItemImageCache {
    // MARK: Recapture Entry Points

    /// Captures sections now, skipping the visibility and recent-activity
    /// tests that recaptureIfWarranted(sections:skipRecentMoveCheck:allowBackgroundCapture:nav:)
    /// applies. This is the unconditional door, for callers that already know a
    /// capture is wanted; the in-flight guards below still apply, so a pass that
    /// finishes after the bar moved is thrown away rather than published.
    ///
    /// ignoreRecentMove lets a deliberate post-reorder refresh keep its result:
    /// the reorder stamps the move timestamp on verification, so without the
    /// bypass the corrective capture is always discarded and the garbled
    /// pre-reorder images stay on screen. Only pass true after the bar settled.
    ///
    /// Returns whether the pass changed anything a consumer could see, which the
    /// live refresh loop uses to back its tick rate off while the bar is static.
    /// Guard exits report false so a skipped capture never drives the ladder.
    /// One pass runs at a time; a request arriving mid-pass shares it or waits for one follow-up. See RecaptureDemand.
    @MainActor
    @discardableResult
    func recaptureNow(
        sections: [MenuBarSection.Name],
        ignoreRecentMove: Bool = false
    ) async -> Bool {
        await recaptureCoalescer.run(
            RecaptureDemand(sections: sections, ignoreRecentMove: ignoreRecentMove),
            capturable: { [weak self] in self?.currentlyCapturableSections(from: $0) ?? $0 },
            pass: { [weak self] demand in
                await self?.runRecapturePass(
                    sections: demand.sections,
                    ignoreRecentMove: demand.ignoreRecentMove
                ) ?? false
            }
        )
    }

    /// The requested sections with live pixels right now; all of them before activation.
    @MainActor
    private func currentlyCapturableSections(
        from sections: [MenuBarSection.Name]
    ) -> [MenuBarSection.Name] {
        guard let appState else { return sections }
        return MenuBarBackendProvider.current.capturableSections(
            from: sections,
            revealedSection: appState.menuBarManager.sectionController.revealedSection
        )
    }

    /// Why a capture admitted earlier may no longer publish, or nil if it still may.
    ///
    /// recapture passes also honour the reset flag and the move cooldown; the
    /// grouped prewarm reveals items itself and answers only to layout and display.
    @MainActor
    func publicationRejection(
        of admission: CapturePublicationAdmission,
        appState: AppState,
        ignoreRecentMove: Bool,
        isRecapturePass: Bool = true
    ) -> CapturePublicationPolicy.Rejection? {
        CapturePublicationPolicy.rejection(
            of: admission,
            layout: appState.itemManager.layoutPublication,
            displayID: appState.itemManager.itemDisplayID,
            isResettingLayout: isRecapturePass && appState.itemManager.isResettingLayout,
            moveWithinCooldown: isRecapturePass && moveActivity?.occurred(within: .seconds(2)) == true,
            ignoreRecentMove: ignoreRecentMove
        )
    }

    /// One uncoalesced pass; reach it through recaptureNow(sections:ignoreRecentMove:).
    @MainActor
    private func runRecapturePass(
        sections: [MenuBarSection.Name],
        ignoreRecentMove: Bool
    ) async -> Bool {
        // False backs the live loop off toward its 1 Hz floor while locked; the
        // first tick after the unlock captures again.
        guard !skipCaptureWhileScreenLocked("recaptureNow") else {
            return false
        }
        guard let appState else {
            MenuBarItemImageCache.diagLog.warning("recaptureNow: appState is nil, aborting")
            return false
        }

        let hasScreenRecording = appState.isPermissionGranted(.screenRecording)
        guard hasScreenRecording else {
            MenuBarItemImageCache.diagLog.debug("recaptureNow: no screen recording permission, aborting")
            return false
        }

        guard let displayID = appState.itemManager.itemDisplayID else {
            // Debug, not warning: at startup the live refresh loop ticks
            // before the first cache pass has assigned the item cache a
            // display, so this fires a handful of times and then never again
            // once the cache settles. Aborting here is the correct action;
            // the next tick succeeds.
            MenuBarItemImageCache.diagLog.debug("recaptureNow: itemCache.displayID is nil, aborting")
            return false
        }

        guard let screen = NSScreen.screens.first(where: {
            $0.displayID == displayID
        }) else {
            MenuBarItemImageCache.diagLog.warning("recaptureNow: no screen found for displayID \(displayID)")
            return false
        }

        guard Self.isMenuBarOnScreen(displayID: displayID) else {
            MenuBarItemImageCache.diagLog.debug(
                "recaptureNow: menu bar on display \(displayID) is off screen; keeping prior images"
            )
            requestInventoryRefresh(reason: "menu bar on display \(displayID) is off screen")
            return false
        }

        let scale = screen.backingScaleFactor

        // Concealed macOS 27 sections have only stale snapshot bounds, so crop
        // them only while RuntimeSectionController has actually revealed their live AX
        // elements. Incomplete / off-window crops clear the prior entry so the
        // app-icon fallback can take over until a complete capture succeeds.
        let sectionsToCapture = currentlyCapturableSections(from: sections)

        // Debug, not notice: the live refresh loop lands here at up to 30 Hz
        // (≥1 Hz even backed off) for as long as any capture consumer is open,
        // and os_log persists .default/notice unconditionally, a persistent
        // system-log write per tick even with the diagnostic file disabled.
        MenuBarItemImageCache.diagLog.debug("recaptureNow: displayID=\(screen.displayID) backingScaleFactor=\(Double(scale)) hasNotch=\(screen.hasNotch) menuBarHeight=\(Double(screen.getMenuBarHeightEstimate())) sections=\(sectionsToCapture.map(\.logString))")

        // Nothing is awaited between the guards above and the admission this
        // call opens with.
        return await runRecapturePass(
            capturing: sectionsToCapture,
            displayID: displayID,
            ignoreRecentMove: ignoreRecentMove,
            appState: appState
        ) { section in
            await captureImages(for: section, appState: appState)
        }
    }

    /// The pass once its screen is known: admits it, captures each section and
    /// hands the lot to commitRecapturePass(_:admission:ignoreRecentMove:appState:).
    ///
    /// captureSection is the pass's only pixel source, which lets a test drive
    /// the admission and the commit with a scripted reader instead of a screen.
    @MainActor
    func runRecapturePass(
        capturing sectionsToCapture: [MenuBarSection.Name],
        displayID: CGDirectDisplayID,
        ignoreRecentMove: Bool,
        appState: AppState,
        captureSection: @MainActor (MenuBarSection.Name) async -> CapturePass
    ) async -> Bool {
        guard !prewarmSlot.standsDown("recaptureNow") else { return false }
        // Before the first await: what this pass publishes must still describe the layout it started from. See publicationRejection(of:).
        let admission = CapturePublicationPolicy.admit(
            layout: appState.itemManager.layoutPublication,
            displayID: displayID
        )
        // Every section's crops, invalidations, strikes and recoveries; none of
        // it touches the cache before the commit.
        var pass = CapturePass()

        for section in sectionsToCapture {
            guard !Task.isCancelled else {
                MenuBarItemImageCache.diagLog.debug("recaptureNow: cancelled before capturing \(section.logString)")
                return false
            }

            guard !appState.itemManager.itemCache[section].isEmpty else {
                continue
            }

            let sectionResult = await captureSection(section)

            guard !skipCaptureWhileScreenLocked("completed recapture") else { return false }

            // Discard when a move landed (or is still running) while this
            // capture was in flight: the crops were taken from a bar that
            // is not where it will settle. The cooldown test must be != true: != false
            // would discard every capture taken on a quiet bar and keep the
            // ones taken mid-move. ignoreRecentMove waives only the cooldown
            // of a move that finished before admission, never a newer one.
            // Checked here as well as in the commit so a stale pass stops
            // before it screenshots the next section.
            if let rejection = publicationRejection(
                of: admission, appState: appState, ignoreRecentMove: ignoreRecentMove
            ) {
                MenuBarItemImageCache.diagLog.debug(
                    "recaptureNow: discarding in-flight capture (\(String(describing: rejection)))"
                )
                return false
            }

            if sectionResult.captured.isEmpty {
                if sectionResult.suggestsStaleInventory(in: section) {
                    requestInventoryRefresh(reason: "visible pass captured nothing")
                }
                // Expected for off-screen sections (e.g. hidden): live refresh
                // (refreshImages) handles those items. Only a real concern for
                // the visible section, check the capture logs for details.
                MenuBarItemImageCache.diagLog.debug(
                    "captureImages: no images captured for \(section.logString) (off-screen or transient failure)"
                )
            }
            pass.absorb(sectionResult)
        }

        return commitRecapturePassSavingConcealed(
            pass, admission: admission, ignoreRecentMove: ignoreRecentMove, appState: appState
        )
    }

    /// Asks for a fresh inventory walk, at most every 2 s.
    ///
    /// The capture display and item frames come from the last walk. With several displays
    /// macOS moves or hides the active bar as focus changes, so until the next scheduled walk
    /// every pass reads a bar the items have left and the panes keep their app icons.
    @MainActor
    func requestInventoryRefresh(reason: String) {
        let now = ContinuousClock.now
        if let last = lastInventoryRefreshRequest, now - last < .seconds(2) {
            return
        }
        lastInventoryRefreshRequest = now
        MenuBarItemImageCache.diagLog.debug("recaptureNow: \(reason); refreshing the item inventory")
        Task { @MainActor [weak self] in
            await self?.appState?.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
        }
    }

    /// Skip bars slid above their display; unknown geometry still permits capture.
    @MainActor
    static func isMenuBarOnScreen(displayID: CGDirectDisplayID) -> Bool {
        guard let host = NSRunningApplication.runningApplications(
            withBundleIdentifier: SharedConstants.menuBarHostingBundleID
        ).first else { return true }
        let barFrames = Bridging.getMenuBarWindowIDs(forProcess: host.processIdentifier, skipWidthFilter: true)
            .compactMap { Bridging.getWindowBounds(for: $0) }
        return isBarOnScreen(
            barFrames: barFrames,
            display: CGDisplayBounds(displayID),
            displays: NSScreen.screens.map { CGDisplayBounds($0.displayID) }
        )
    }

    /// Whether the screen is locked, in which case pass skips its capture.
    ///
    /// Skipping before any item is attempted keeps the lock screen's bad crops
    /// out of recordCaptureFailure(for:), so a lock never blacklists items.
    /// Only transitions are logged, since the live loop calls this every tick.
    func skipCaptureWhileScreenLocked(_ pass: String) -> Bool {
        let locked = screenIsLocked()
        if screenLockTransitions.update(locked) {
            if locked {
                MenuBarItemImageCache.diagLog.info(
                    "\(pass): screen is locked; skipping item captures until it unlocks"
                )
            } else {
                MenuBarItemImageCache.diagLog.info("\(pass): screen unlocked; item captures resume")
            }
        }
        return locked
    }

    func containsTagMatchingIgnoringWindowID(
        _ tags: Set<MenuBarItemTag>,
        target: MenuBarItemTag
    ) -> Bool {
        for tag in tags where tag.matchesIgnoringWindowID(target) {
            return true
        }
        return false
    }

    /// Clears all cached images and failure tracking.
    @MainActor
    func clearAll() {
        removeAllCaptures()
        accessTimestamps.removeAll()
        accessCounter = 0
        failedCapturesLock.withLock { $0.removeAll() }
        volatilityIndex.removeAll()
        // Allow the deferred disk load to run again on the next consumer
        // open. Harmless when the caller also deleted the disk files
        // (layout reset), the reload finds nothing and returns.
        hasLoadedFromDisk = false
        // A load already decoding was started for the cache that just went
        // away, so its images are no longer wanted.
        invalidateDiskLoad()
    }

    /// Rebuilds the cache after "Use app icons instead of live previews"
    /// turns off.
    ///
    /// Clearing is unconditional so no entry that rotted while the preference
    /// was on can be shown again. Eager recapture only happens while a capture
    /// consumer is visible; otherwise the layout pane's own preload fills the
    /// gaps the next time it opens.
    @MainActor
    func handleLivePreviewsReenabled() {
        clearAll()
        guard hasVisibleCaptureConsumer() else { return }
        currentUpdateTask?.cancel()
        currentUpdateTask = Task { [weak self] in
            guard let self else { return }
            await self.recaptureNow(sections: MenuBarSection.Name.allCases)
            self.saveToDisk()
        }
    }
}
