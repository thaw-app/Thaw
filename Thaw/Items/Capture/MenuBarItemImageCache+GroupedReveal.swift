//
//  MenuBarItemImageCache+GroupedReveal.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import Cocoa
import MenuBarModel
import ThawCapture

extension MenuBarItemImageCache {
    /// Reveals concealed items a few at a time and captures each group from
    /// one screenshot pair.
    ///
    /// Shared by the Thaw Bar / layout-pane prewarm and the overlay refresh so
    /// both pay the grouped cost: one reveal, one poll loop resolving every
    /// member from the same AX enumeration, one render settle and one
    /// screenshot pair per group of the display's batch size. Revealing one
    /// item at a time would keep a dynamic-title neighbour from flickering,
    /// but makes an N-item prewarm N reveals long. Notched displays are the
    /// exception (see revealBatchSize(hasNotch:)).
    ///
    /// Callers filter items first (missing-only, blacklist, native overflow)
    /// and check for cancellation before the first reveal. Merge semantics: a
    /// fresh crop replaces the entry unless
    /// preferredCachedImage(existing:candidate:) keeps the old one, an
    /// unchanged crop is not republished, and a miss drops a blank or
    /// chevron-width entry so the thumbnail falls back to the app icon.
    private func captureConcealedItemsByGroupedReveal(
        _ items: [MenuBarItem],
        controller: any MenuBarSectionControlling,
        displayID: CGDirectDisplayID,
        scale: CGFloat
    ) async -> [MenuBarItem] {
        guard !items.isEmpty, !Task.isCancelled,
              !skipCaptureWhileScreenLocked("grouped reveal capture"),
              let appState else { return [] }

        // Before the first await: the display the caller resolved these items
        // and displayID against. Every batch answers to this one.
        let admittedDisplayID = appState.itemInventory.itemDisplayID

        // Hold the capture service open across every batch, the way the live
        // refresh loop holds it across every tick. Each batch takes a hosting
        // and a strip screenshot, and with no other consumer registered the
        // helper watches its last session close between them and schedules its
        // exit, so a nine-item prewarm can pay several process launches for
        // one logical operation. The hold is scoped to this call rather than
        // left open: a prewarm that finished should let the helper go.
        let holdsCaptureService = ScreenCapture.routesThroughCaptureService
        if holdsCaptureService {
            await MenuBarCaptureServiceClient.shared.beginLiveConsumer()
        }
        defer {
            if holdsCaptureService {
                await MenuBarCaptureServiceClient.shared.endLiveConsumer()
            }
        }

        let batchSize = Self.revealBatchSize(
            hasNotch: NSScreen.screen(for: displayID)?.hasNotch ?? false
        )
        return await captureRevealBatches(
            items.chunks(ofCount: batchSize).map(Array.init),
            controller: controller,
            target: RevealCaptureTarget(displayID: displayID, admittedDisplayID: admittedDisplayID, scale: scale),
            appState: appState,
            sources: RevealCaptureSession.Sources(
                settledItems: { batch in
                    await RevealCaptureSession.waitForRevealedItems(matching: batch) {
                        let live = await MenuBarItem.getMenuBarItems(on: displayID)
                        appState.itemManager.noteRetiredNames(onBar: live)
                        return live
                    }
                },
                renderSettle: { await RevealCaptureSession.settleRevealedPixels($0, displayID: displayID, reader: LiveMenuBarCaptureReader()) },
                reader: LiveMenuBarCaptureReader(),
                mayReveal: { ConcealedPrewarmGate.mayReveal(for: appState) }
            )
        )
    }

    /// The reveal loop of captureConcealedItemsByGroupedReveal(_:controller:displayID:scale:),
    /// one batch after another, stopping at the first batch that may not publish.
    ///
    /// admittedDisplayID is the item cache's display when the caller chose
    /// displayID. It is not re-read per batch: pixels are taken from
    /// displayID whatever happens, so a display switch while a reveal settles
    /// must reject the batch rather than become its new baseline.
    func captureRevealBatches(
        _ batches: [[MenuBarItem]],
        controller: any MenuBarSectionControlling,
        target: RevealCaptureTarget,
        appState: AppState,
        sources: RevealCaptureSession.Sources
    ) async -> [MenuBarItem] {
        let session = RevealCaptureSession(
            sources: sources,
            displayID: target.displayID,
            reveal: { appState.itemManager.revealTemporarily($0, controller: controller) },
            conceal: { controller.concealTemporarilyRevealedItemUnlessHeld($0) },
            waitWhileMoving: { await self.moveActivity?.waitUntilIdle() },
            isLocked: { self.skipCaptureWhileScreenLocked($0) },
            cropper: boundsCropper,
            shouldSkip: { self.shouldSkipCapture(for: $0) },
            admit: {
                let admission = CapturePublicationPolicy.admit(
                    layout: appState.itemManager.layoutPublication,
                    displayID: target.admittedDisplayID
                )
                // A move already running, or a display that switched while the
                // reveal settled: do not screenshot a bar this batch cannot publish.
                if let rejection = self.publicationRejection(
                    of: admission, appState: appState, ignoreRecentMove: true, isRecapturePass: false
                ) {
                    MenuBarItemImageCache.diagLog.debug(
                        "grouped reveal capture: not capturing batch, stopping (\(String(describing: rejection)))"
                    )
                    return nil
                }
                return admission
            },
            commit: { captureResult, revealed, admission in
                self.commitRevealedBatch(
                    captureResult, revealed: revealed, admission: admission, appState: appState
                )
            }
        )
        return await session.capture(batches)
    }

    /// Publishes one revealed batch, or leaves the cache exactly as it was.
    /// False when the batch was rejected.
    ///
    /// Synchronous for the reason commitRecapturePass(_:admission:ignoreRecentMove:appState:)
    /// is: nothing is awaited between the validity check and the ledger, the
    /// dropped misses and the images.
    func commitRevealedBatch(
        _ captureResult: CapturePass,
        revealed: [(requested: MenuBarItem, live: MenuBarItem)],
        admission: CapturePublicationAdmission,
        appState: AppState
    ) -> Bool {
        guard !skipCaptureWhileScreenLocked("publishing capture batch") else { return false }
        if let rejection = publicationRejection(
            of: admission, appState: appState, ignoreRecentMove: true, isRecapturePass: false
        ) {
            MenuBarItemImageCache.diagLog.debug(
                "grouped reveal capture: discarding batch and stopping (\(String(describing: rejection)))"
            )
            return false
        }
        commitCaptureLedger(of: captureResult, notingRevealed: revealed)

        // A cancel, usually the Thaw Bar closing, also drops the strip's capture
        // ticket, so the misses after it say nothing about the items.
        let stoppedEarly = Task.isCancelled
        if !stoppedEarly {
            for tag in captureResult.invalidatedTags {
                if !captureResult.unconditionallyInvalidatedTags.contains(tag),
                   let existing = capturesByTag[tag],
                   Self.isTrustedGlyph(existing)
                {
                    continue
                }
                removeCapture(for: tag)
                accessTimestamps.removeValue(forKey: tag)
            }
        }

        let itemWidths = listedItemWidths()
        for pair in revealed {
            // The capture result is keyed by the fresh AX item, while the
            // cache is keyed by the concealed snapshot the caller holds.
            let tag = pair.requested.tag
            guard let image = captureResult.captured[pair.live.tag] else {
                // A miss never wipes a settled glyph. A blank or chevron-width
                // entry goes, so a failed reveal cannot leave a stale thumbnail behind.
                if !stoppedEarly,
                   let existing = capturesByTag[tag],
                   !Self.isTrustedGlyph(existing)
                {
                    removeCapture(for: tag)
                    accessTimestamps.removeValue(forKey: tag)
                }
                continue
            }
            if storeRevealedPicture(image, of: pair.requested, listedWidths: itemWidths) {
                updateAccessOrder(for: tag)
            }
        }
        return true
    }

    /// The prewarm over this cache and the live bar. Only Capture Hidden Items runs it.
    func concealedPrewarm() -> RevealCapturePrewarm {
        RevealCapturePrewarm(
            slot: prewarmSlot,
            isLocked: { self.skipCaptureWhileScreenLocked($0) },
            mayReveal: { ConcealedPrewarmGate.mayReveal(for: self.appState) },
            // A retired name never comes back to the bar, so revealing it costs a full wait for nothing.
            sectionItems: { section in
                self.appState.map { $0.itemManager.itemCache.leavingOut(retired: $0.itemManager.retiredItemNames)[section] }
            },
            displayID: {
                self.appState?.itemInventory.itemDisplayID ?? Bridging.activeMenuBarDisplayID
            },
            isNativeOverflowActive: { self.appState?.menuBarManager.sectionController.isNativeOverflowActive(on: $0) == true },
            cachedImage: { self.image(for: $0) },
            wouldAttemptCapture: { self.wouldAttemptCapture(of: $0) },
            forgetFailures: { self.clearCaptureFailures(tags: $0) },
            captureSection: { items, displayID in
                guard let controller = self.appState?.menuBarManager.sectionController else { return [] }
                let scale = NSScreen.screen(for: displayID)?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
                // A blank or chevron-width entry the reveal cannot better is dropped, so the
                // Layout thumbnail falls back to the app icon.
                return await self.captureConcealedItemsByGroupedReveal(
                    items, controller: controller, displayID: displayID, scale: scale
                )
            },
            save: { self.saveToDisk() }
        )
    }
}
