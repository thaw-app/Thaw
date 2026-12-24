//
//  LayoutBarPaddingView+Placement.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel

extension LayoutBarPaddingView {
    /// The layout view's arranged views.
    var arrangedViews: [LayoutBarArrangedView] {
        get { container.arrangedViews }
        set { container.arrangedViews = newValue }
    }

    func layoutWatchdogDuration() -> Duration {
        MenuBarItemManager.layoutWatchdogTimeout
    }

    @MainActor
    func resetStabilizingStateIfNeeded() async {
        if isStabilizing {
            isStabilizing = false
            setDimmed(false)
            container.acceptsViewUpdates = true
        }
    }

    func setDimmed(_ visible: Bool) {
        LayoutBarMotion.fade(container, to: visible ? 0.6 : 1.0)
    }

    /// Whether items in the section currently have live AX elements to reorder.
    func sectionIsPhysicallyLive(
        _ section: MenuBarSection.Name,
        controller: (any MenuBarSectionControlling)?
    ) -> Bool {
        switch section {
        case .visible: // Under Native hiding the row also lists items that are not on the bar, so a drop records the order first.
            return container.appState?.itemManager.host.isNativeHidingActive() != true
        case .hidden:
            guard let revealed = controller?.revealedSection else {
                return false
            }
            return revealed == .hidden || revealed == .alwaysHidden
        case .alwaysHidden:
            return controller?.revealedSection == .alwaysHidden
        }
    }

    /// Builds the ordered item list from the layout bar's current visual
    /// arrangement. The visible Thaw control (Thaw.ControlItem.Visible) is
    /// included so a layout-bar drag can commit the icon's new slot; hidden
    /// section dividers stay structural and are omitted.
    static func layoutItemsForPersistence(from arrangedViews: [LayoutBarArrangedView]) -> [MenuBarItem] {
        persistableItems(from: arrangedViews.map(\.kind))
    }

    /// The pure kind-list form, so the expansion rule can be tested without a
    /// view tree, LayoutBarArrangedView.kind is get-only and the concrete
    /// views need an AppState.
    static func persistableItems(from kinds: [LayoutBarArrangedView.Kind]) -> [MenuBarItem] {
        kinds.flatMap { kind -> [MenuBarItem] in
            switch kind {
            case let .item(item):
                if item.isControlItem {
                    return item.tag.matchesVisibleControlItem ? [item] : []
                }
                return [item]
            case .opaqueSlot, .newItemsBadge:
                return []
            }
        }
    }

    func orderedLayoutItems() -> [MenuBarItem] {
        Self.layoutItemsForPersistence(from: arrangedViews)
    }

    /// Ensures the dragged item remains in the intended section and its icon appears.
    func stabilizePlacement(
        of item: MenuBarItem,
        to destination: MenuBarItemManager.MoveDestination,
        expectedSection: MenuBarSection.Name,
        appState: AppState,
        anchorFallbacks: [MenuBarItemManager.MoveDestination] = []
    ) async {
        await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)

        func isInExpectedSection() -> Bool {
            appState.itemManager.itemCache[expectedSection].contains { $0.tag == item.tag }
        }

        if !isInExpectedSection() {
            // Allow macOS a brief moment to settle, then retry once.
            try? await Task.sleep(for: .milliseconds(120))
            do {
                let recoveringStrandedVisibleControl = MenuBarItemGeometry.isStrandedVisibleControl(
                    item, screens: BarAxis.liveDisplayBounds()
                )
                // A divider-anchored destination is a deliberate section
                // transition; without the opt-in, move() refuses control
                // item targets on macOS 27.
                // User-driven placement recovery: preempt background reconcile.
                try await appState.itemManager.move(
                    item: item,
                    to: destination,
                    options: ItemMoveOptions(allowSectionBoundaryTarget: destination.targetItem.isControlItem, allowParkedOffMenuBarSource: recoveringStrandedVisibleControl, anchorFallbacks: anchorFallbacks, isUserInitiated: true)
                )
                await appState.itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
            } catch {
                Self.diagLog.error("Stabilize move failed: \(error)")
            }
        }

        // Refresh images so icons show immediately in the UI without clearing to avoid temporary gaps.
        await MainActor.run {
            appState.imageCache.performCacheCleanup()
        }
        // No concealed-glyph prewarm here: the dropped item's glyph is already
        // cached, and gap-filling the concealed sections after every drop
        // flashes the whole hidden set on the live bar. The pane's gap-fill
        // runs when it opens and from the stabilize watchdog instead.
        await appState.imageCache.recaptureNow(sections: MenuBarSection.Name.allCases)
    }
}
