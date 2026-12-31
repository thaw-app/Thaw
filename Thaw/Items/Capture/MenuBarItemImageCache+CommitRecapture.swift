//
//  MenuBarItemImageCache+CommitRecapture.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel

extension MenuBarItemImageCache {
    /// Publishes a finished pass, or leaves the cache exactly as it was.
    ///
    /// Synchronous on purpose. The validity check, the failure ledger, the
    /// invalidations and the images land with nothing awaited between them, so
    /// no move can start after the check and before the write. A rejected pass
    /// changes neither pixels nor bookkeeping.
    @MainActor
    func commitRecapturePass(
        _ pass: CapturePass,
        admission: CapturePublicationAdmission,
        ignoreRecentMove: Bool,
        appState: AppState
    ) -> Bool {
        guard !skipCaptureWhileScreenLocked("publishing recapture") else { return false }
        // Images, invalidations and strikes alike go stale with the layout.
        if let rejection = publicationRejection(
            of: admission, appState: appState, ignoreRecentMove: ignoreRecentMove
        ) {
            MenuBarItemImageCache.diagLog.debug(
                "recaptureNow: discarding completed capture (\(String(describing: rejection)))"
            )
            return false
        }
        // Ahead of the guard below: a pass with only strikes or recoveries to
        // report still reports them.
        commitCaptureLedger(of: pass)

        // Do NOT check Task.isCancelled here: if any captures succeeded (e.g.
        // the prewarm completed its hidden-section AX crop), we must apply them
        // even when the parent task was cancelled mid-settle (user re-clicked the
        // ThawBar before the settle delay expired). The per-section guard above
        // already prevents starting new captures when cancelled.
        // Also apply when we only have invalidations (incomplete native-hidden
        // crops) so stale priors are cleared for the app-icon fallback.
        guard !pass.captured.isEmpty || !pass.invalidatedTags.isEmpty else { return false }

        // Get the set of valid item tags from all sections to clean up stale entries
        let allValidTags = Set(
            appState.itemInventory.managedItems.map(\.tag)
        )

        // Plus the tags of items the section controller has assigned (their snapshots). A
        // concealed item can briefly fall out of managedItems between conceal
        // and the snapshot re-add; without this it would lose its last-good icon
        // here and show a blank Hidden slot after a visible→hidden move.
        let assignedSnapshotTags = appState.menuBarManager.sectionController.assignedSnapshotTags

        let beforeCount = capturesByTag.count
        // Pre-apply snapshot for the changeless-pass report in publishCaptures.
        let preApplyImages = capturesByTag

        var didChange = dropDisprovenCaptures(of: pass)
        evictCaptures(notIn: allValidTags.union(assignedSnapshotTags).union(CapturedTagValidity.recordedTags(lookAlikeIdentifiers(in: appState))))
        markMostRecentlyUsed(pass.captured.keys)
        if dropSupersededCaptures(by: Set(pass.captured.keys)) {
            didChange = true
        }
        recordVolatility(of: pass.captured, appState: appState)
        didChange = publishCaptures(pass.captured, replacing: preApplyImages, alreadyChanged: didChange)

        // Prune against the item cache (every managed item, hidden ones
        // included), NOT capturesByTag.keys: at cold start the image cache is
        // near-empty (30 s disk TTL), and pruning on it destroyed most
        // freshly-loaded persisted records.
        volatilityIndex.prune(keeping: Set(appState.itemInventory.managedItems.map(\.tag)))
        volatilityIndex.logDistributionIfChanged()

        evictLeastRecentlyUsed(protecting: allValidTags)

        // Remove stale timestamps for images that no longer exist
        accessTimestamps = accessTimestamps.filter { capturesByTag.keys.contains($0.key) }

        logCacheSize(countBefore: beforeCount)
        return didChange
    }

    /// Removes the priors a pass proved unusable. Returns whether any image went.
    @MainActor
    private func dropDisprovenCaptures(of pass: CapturePass) -> Bool {
        var didChange = false
        // Drop priors that this pass proved unusable (incomplete crop /
        // off-window), but keep a settled non-blank glyph when the new
        // pass has no replacement. Clearing those priors causes "double
        // arrow" and app-icon churn on macOS 27 when Layout opens.
        // Ordinary concealment-proven tags skip the retention heuristic.
        // Governable system extras can retain the last settled visible glyph.
        var retainedPriorCount = 0
        for tag in pass.invalidatedTags {
            if !pass.unconditionallyInvalidatedTags.contains(tag),
               pass.captured[tag] == nil,
               let existing = capturesByTag[tag],
               Self.isTrustedGlyph(existing)
            {
                retainedPriorCount += 1
                continue
            }
            // Only touch the published dictionary when the tag is actually
            // in it: removing an absent key still counts as a mutation to
            // the observation registrar, and invalidations routinely name
            // tags the cache never held.
            if capturesByTag[tag] != nil {
                removeCapture(for: tag)
                didChange = true
            }
            accessTimestamps.removeValue(forKey: tag)
        }
        if !pass.invalidatedTags.isEmpty {
            let clearedCount = pass.invalidatedTags.count - retainedPriorCount
            if clearedCount > 0 {
                MenuBarItemImageCache.diagLog.debug(
                    "recaptureNow: cleared \(clearedCount) prior image(s) for app-icon fallback"
                )
            }
            if retainedPriorCount > 0 {
                MenuBarItemImageCache.diagLog.debug(
                    "recaptureNow: retained \(retainedPriorCount) settled prior image(s)"
                )
            }
        }
        return didChange
    }

    @MainActor
    private func evictCaptures(notIn knownTags: Set<MenuBarItemTag>) {
        // Tags with recent capture failures should keep their cached images
        // even if the item temporarily left the item cache (e.g. a transient
        // menu bar item whose window briefly disappeared). This prevents
        // the ThawBar and search from showing empty icons while the item's
        // app is still running.
        let recentlyFailedTags = failedCapturesLock.withLock { Set($0.keys) }

        // Remove images for items that no longer exist in the item cache,
        // but preserve images for items that have recent capture failures
        // (they may reappear shortly with a new window ID) and for
        // section-controller-assigned items (concealed items mid-re-add).
        // Use matchesIgnoringWindowID for non-system items so disk-loaded
        // entries are not incorrectly evicted when their windowID is nil.
        //
        // Assigned back only when the filter dropped something: a
        // same-contents reassignment still invalidates every observer.
        // validateAndCleanupInvalidEntries(preserving:) applies the same rule, so it isn't run again here.
        let validity = CapturedTagValidity(keeping: knownTags.union(recentlyFailedTags))
        let survivingImages = capturesByTag.filter { key, _ in validity.keeps(key) }
        if survivingImages.count != capturesByTag.count {
            replaceCaptures(with: survivingImages)
        }
    }

    @MainActor
    private func markMostRecentlyUsed(_ tags: some Sequence<MenuBarItemTag>) {
        for tag in tags {
            accessCounter += 1
            accessTimestamps[tag] = accessCounter
        }
    }

    /// Returns whether any image was removed.
    @MainActor
    private func dropSupersededCaptures(by newKeysSet: Set<MenuBarItemTag>) -> Bool {
        var didChange = false
        // Remove old entries whose (namespace, title, instanceIndex) matches a
        // new entry but with a different windowID. After a monitor reconnect,
        // items may get new windowIDs, causing duplicate cache entries for the
        // same logical item. Keep only the latest capture (newImages wins).
        let staleKeys = capturesByTag.keys.filter { oldKey in
            guard !oldKey.isSystemItem, !newKeysSet.contains(oldKey) else {
                return false
            }
            return containsTagMatchingIgnoringWindowID(newKeysSet, target: oldKey)
        }
        for tag in staleKeys {
            if removeCapture(for: tag) != nil {
                didChange = true
            }
            accessTimestamps.removeValue(forKey: tag)
        }
        return didChange
    }

    @MainActor
    private func recordVolatility(of newImages: [MenuBarItemTag: MenuBarItemGlyphCapture], appState: AppState) {
        // Record volatility before merging. This is the macOS 27 hook:
        // refreshImages (the other observation point) is unreachable on
        // 27 because the live refresh loop routes here instead. Items
        // absent from capturesByTag are a first sighting, not a change, so they
        // must not count against stability.
        //
        // Stand down entirely inside the restriction settle window: an
        // assertion rebuild shifts every item's crop, so pixel-diffing
        // across one marks unrelated items as changed on the same tick.
        // Skipping is cheap; polluted tallies are not.
        let isSettling = appState.barSettling.hold(for: .layoutReorder) != nil
        if !isSettling {
            for (tag, newImage) in newImages {
                guard let existing = capturesByTag[tag] else { continue }
                volatilityIndex.record(
                    tag: tag,
                    changed: !MenuBarItemGlyphCapture.isVisuallyEqual(existing, newImage)
                )
            }
        }
    }

    /// Merges new images into the cache. Returns whether the pass changed anything.
    @MainActor
    private func publishCaptures(
        _ newImages: [MenuBarItemTag: MenuBarItemGlyphCapture],
        replacing preApplyImages: [MenuBarItemTag: MenuBarItemGlyphCapture],
        alreadyChanged: Bool
    ) -> Bool {
        // Merge in the new images, preferring settled glyphs over blank or
        // much-narrower (chevron-bleed) candidates; see mergeNewImages.
        //
        // The merge runs on a local copy. capturesByTag is the one
        // property every glyph consumer observes, and the live refresh
        // loop lands here at up to 30 Hz; merging into it in place would
        // invalidate the ThawBar, the search rows and the layout item
        // views on every tick, including the common one where the merge
        // kept every glyph it already had.
        var mergedImages = capturesByTag
        mergeNewImages(newImages, into: &mergedImages)

        // A pass that only re-proved what the cache already holds is
        // changeless: the merge preferred the existing glyphs, and every
        // genuine replacement is visually different from the snapshot
        // above. Feeds the live refresh loop's back-off ladder.
        let isChanged = alreadyChanged || newImages.keys.contains { tag in
            guard let merged = mergedImages[tag] else { return false }
            return !MenuBarItemGlyphCapture.isVisuallyEqual(preApplyImages[tag], merged)
        }

        // Publish only when this pass changed something. A newly seen
        // tag always does (its snapshot entry is nil), and a tag the
        // invalidation loop dropped and the merge put back was already
        // counted there. The count check covers the one gap: a tag the
        // validity filter above evicted and this pass recaptured with
        // the same pixels, which must still be put back.
        if isChanged || mergedImages.count != capturesByTag.count {
            replaceCaptures(with: mergedImages)
        }
        return isChanged
    }

    @MainActor
    private func evictLeastRecentlyUsed(protecting protectedTags: Set<MenuBarItemTag>) {
        // Enforce cache size limit using LRU eviction, but never evict
        // items that still exist in the menu bar (valid item tags).
        // This prevents thrashing the cache for visible items when
        // many transient items come and go (e.g. monitor hotplug).
        if capturesByTag.count > Self.maxCacheSize {
            let excessCount = capturesByTag.count - Self.maxCacheSize
            let tagsToRemove = leastRecentlyUsedTags(
                count: excessCount,
                excluding: protectedTags
            )

            for tag in tagsToRemove {
                removeCapture(for: tag)
                accessTimestamps.removeValue(forKey: tag)
            }

            if !tagsToRemove.isEmpty {
                MenuBarItemImageCache.diagLog.info(
                    "LRU cache eviction: removed \(tagsToRemove.count) least recently used images (\(protectedTags.count) protected)"
                )
            }
        }
    }

    @MainActor
    private func logCacheSize(countBefore beforeCount: Int) {
        let afterCount = capturesByTag.count
        let finalAccessOrderCount = accessTimestamps.count
        let totalRemoved = beforeCount - afterCount

        // Log cache status for monitoring (verbose only when needed)
        if afterCount > 30 || totalRemoved > 0 {
            MenuBarItemImageCache.diagLog.info(
                "Image cache: \(afterCount) images, LRU order: \(finalAccessOrderCount) entries (removed \(totalRemoved) stale+invalid images)"
            )
        }

        // Warning if cache and access order are out of sync
        if afterCount != finalAccessOrderCount {
            MenuBarItemImageCache.diagLog.warning(
                "Cache inconsistency: \(afterCount) cached images vs \(finalAccessOrderCount) LRU entries"
            )
        }
    }
}
