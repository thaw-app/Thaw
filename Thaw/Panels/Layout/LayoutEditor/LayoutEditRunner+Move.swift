//
//  LayoutEditRunner+Move.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Moving one item on the menu bar to where it was dropped.
extension LayoutEditRunner {
    struct ItemMove {
        let item: MenuBarItem
        let destination: MoveDestination
        /// Where else the item can go when the destination's anchor is gone.
        let fallbacks: [MoveDestination]
        let order: [MenuBarItem]
        let previousOrder: [MenuBarItem]?
        let section: MenuBarSection.Name

        /// The apps the item and its anchor belong to.
        var owners: Set<pid_t> {
            let anchor = destination.targetItem
            return Set([item.ownerPID, item.sourcePID, anchor.ownerPID, anchor.sourcePID].compactMap(\.self))
        }
    }

    func start(_ move: ItemMove, on surface: (any LayoutEditSurface)?, finish: @escaping @MainActor () -> Void) {
        Task { @MainActor [weak surface] in
            guard let surface else { return }
            guard !surface.isStabilizing else {
                finish()
                return
            }
            surface.isStabilizing = true
            surface.setDimmed(true)
            // Increased delay to allow macOS to settle after operations like Reset Layout.
            // Prevents transient errors when dragging items immediately after reset.
            guard (try? await engine.sleep(.milliseconds(150))) != nil else {
                surface.isStabilizing = false
                surface.setDimmed(false)
                finish()
                return
            }

            let watchdog = watch(surface)
            await carryOut(move)
            watchdog.cancel()
            surface.isStabilizing = false
            surface.setDimmed(false)
            await engine.refresh()
            if let neighbors = surface.badgeNeighbors {
                placeBadge(neighbors, in: move.section)
            }
            finish()
        }
    }

    /// Frees the bar when a move outlasts every step that could end it.
    private func watch(_ surface: any LayoutEditSurface) -> Task<Void, Never> {
        Task { @MainActor [weak surface] in
            guard surface != nil else { return }
            try? await engine.sleep(MenuBarItemManager.layoutWatchdogTimeout + .seconds(1))
            guard !Task.isCancelled else { return }
            surface?.resetStabilizingStateIfNeeded()
            await engine.refresh()
            await engine.recapture()
        }
    }

    private func carryOut(_ move: ItemMove) async {
        do {
            // false means unfulfilled, not success. Never turn it into
            // a saved full-section request that moves other items instead.
            guard try await moveRetryingOnce(move) else { throw MenuBarItemManager.EventError.cannotComplete }
            guard let liveItems = await engine.readLiveItems(move.owners) else {
                throw MenuBarItemManager.EventError.cannotComplete
            }
            try Task.checkCancellation()
            guard let completedOrder = OrderRecording.sectionOrderAfterCompletedMove(
                of: move.item,
                proposedOrder: move.order,
                liveItems: liveItems
            ) else { throw MenuBarItemManager.EventError.cannotComplete }
            appState.menuBarManager.sectionController.setLaneOrder(from: completedOrder, for: move.section)
            await stabilize(move)
            // Only now: a refused or failed move leaves nothing to undo.
            LayoutReorderUndo.register(move.order, previous: move.previousOrder, of: move.item, section: move.section, appState: appState)
        } catch {
            Self.diagLog.error("Error moving menu bar item: \(error)")
            // The system event-driven move sometimes throws cannotComplete
            // after macOS has already settled the item into the requested
            // slot: the click sequence bounces the item past the target
            // and back during verification, but a subsequent reconciliation
            // lands it where the user asked. Resample the cache after a
            // short settle window and only show the alert when the item
            // is NOT in the position the user actually dragged it to;
            // showing it for a move that visibly worked is a false alarm.
            try? await engine.sleep(.milliseconds(250))
            await engine.refresh()
            // Verification must come from fresh AX order inside
            // MenuBarItemManager. The layout cache may still contain the
            // user's visual drop intent, so do not treat it as proof.
            await ReorderDropOutcome.reportFailure(of: move.item, to: move.destination, appState: appState, log: Self.diagLog) {
                await engine.readLiveItems($0)
            }
        }
    }

    private func options(for move: ItemMove) -> ItemMoveOptions {
        // A divider-anchored destination is a deliberate section transition;
        // without the opt-in, move() refuses control item targets on macOS 27.
        // A layout-pane drop is the user's direct action: it must preempt
        // an in-flight background reconcile on the serial gate.
        ItemMoveOptions(
            allowSectionBoundaryTarget: move.destination.targetItem.isControlItem,
            allowParkedOffMenuBarSource: MenuBarItemGeometry.isStrandedVisibleControl(move.item, screens: BarAxis.liveDisplayBounds()),
            anchorFallbacks: move.fallbacks,
            isUserInitiated: true
        )
    }

    /// The first attempt can fail while the bar is still settling after
    /// a reset or a fresh reveal, by throwing or by answering false;
    /// retries once either way, with refreshed bounds.
    private func moveRetryingOnce(_ move: ItemMove) async throws -> Bool {
        let options = options(for: move)
        do {
            if try await engine.move(move.item, move.destination, options) { return true }
        } catch {
            guard await waitToRetry() else { throw error }
            return try await engine.move(move.item, move.destination, options)
        }
        guard await waitToRetry() else { return false }
        return try await engine.move(move.item, move.destination, options)
    }

    private func waitToRetry() async -> Bool {
        guard (try? await engine.sleep(.milliseconds(150))) != nil else { return false }
        await engine.refresh()
        return true
    }

    /// Ensures the dragged item remains in the intended section and its icon appears.
    private func stabilize(_ move: ItemMove) async {
        await engine.refresh()
        if !appState.itemInventory.itemCache[move.section].contains(where: { $0.tag == move.item.tag }) {
            // Allow macOS a brief moment to settle, then retry once.
            try? await engine.sleep(.milliseconds(120))
            do {
                _ = try await engine.move(move.item, move.destination, options(for: move))
                await engine.refresh()
            } catch {
                Self.diagLog.error("Stabilize move failed: \(error)")
            }
        }

        // Refresh images so icons show immediately in the UI without clearing to avoid temporary gaps.
        engine.dropStalePictures()
        // No concealed-glyph prewarm here: the dropped item's glyph is already
        // cached, and gap-filling the concealed sections after every drop
        // flashes the whole hidden set on the live bar. The pane's gap-fill
        // runs when it opens and from the stabilize watchdog instead.
        await engine.recapture()
    }
}
