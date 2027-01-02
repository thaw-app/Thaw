//
//  MenuBarSwap.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Observation
import ThawUI

/// Trades the Visible and Hidden items, and remembers which way round they are.
@MainActor
@Observable
final class MenuBarSwap {
    private let diagLog = DiagLog(category: "MenuBarManager")
    @ObservationIgnored private weak var appState: AppState?

    func performSetup(with appState: AppState) {
        self.appState = appState
    }

    /// Persist swap orientation so the button label stays correct across relaunches; see clearSwapState().
    private(set) var isSwapped = Defaults.bool(forKey: .swapActive) {
        didSet {
            guard oldValue != isSwapped else { return }
            Defaults.set(isSwapped, forKey: .swapActive)
        }
    }

    /// Cancel superseded swaps to avoid racing whole-bar applies.
    private var swapTask: Task<Void, Never>?

    /// Swap again from this target, not the partially reordered cache, while convergence is in flight.
    private var swapTargetOrder: [String: [String]]?

    /// Profiles and resets reassign every item and invalidate swap state; single-item edits still allow swapping back.
    func clearSwapState() {
        swapTask?.cancel()
        swapTask = nil
        swapTargetOrder = nil
        isSwapped = false
    }

    /// Trades Visible/Hidden with internal order preserved and Always Hidden untouched; swap again to undo.
    /// Persist via profile layout because MenuBarAgent reseats transiently re-allowed bundles at remembered slots.
    /// - Returns: Whether the swap started; refusals show on screen and accepted swaps announce their outcome.
    @discardableResult
    func toggleSwap() -> Bool {
        guard let appState, appState.menuBarManager.sectionController.isOperational else {
            ThawHUD.show(symbol: "arrow.left.arrow.right", text: "Swap isn't ready yet. Try again in a moment.")
            return false
        }
        let manager = appState.menuBarManager
        guard let hidden = manager.section(withName: .hidden), hidden.isEnabled else {
            ThawHUD.show(symbol: "arrow.left.arrow.right", text: "Turn on Hidden to swap")
            return false
        }
        // Profile snapshots preserve closed apps and exclude transient Control Center widgets.
        let snapshot = ProfileLiveState.currentLayoutSnapshot(from: appState)
        let hideable = Dictionary(
            appState.itemInventory.managedItems.map { ($0.uniqueIdentifier, $0.canBeHidden && !$0.isControlItem) },
            uniquingKeysWith: { first, _ in first }
        )
        // Use the previous target so two quick swaps land where they started.
        // Closed apps lack live items; treat unknown IDs as hideable unless macOS pins them.
        let base = swapTargetOrder ?? snapshot.itemOrder ?? [:]
        let order = Self.transmutedOrder(base) {
            hideable[$0] ?? !MoveTargeting.namesPinnedSystemItem($0)
        }
        let visibleKey = MenuBarSectionName.visible.rawValue
        let hiddenKey = MenuBarSectionName.hidden.rawValue
        guard order[visibleKey]?.isEmpty == false || order[hiddenKey]?.isEmpty == false else {
            ThawHUD.show(symbol: "arrow.left.arrow.right", text: "Nothing to swap")
            return false
        }
        var sectionMap = [String: String]()
        for (sectionKey, identifiers) in order {
            for identifier in identifiers {
                sectionMap[identifier] = sectionKey
            }
        }

        // Close reveals so they cannot reconcile against the changing bar.
        for section in manager.sections where !section.isHidden {
            section.hide()
        }

        // Earlier missing-item memory must not shorten this user-requested apply's wait.
        appState.itemManager.forgetMissingRepublishMemory()

        // Apply membership immediately for a responsive button; the slower profile pass only restores each group's order.
        manager.sectionController.applyProfileLayout(itemSectionMap: sectionMap, itemOrder: order)
        swapTask?.cancel()
        swapTargetOrder = order
        isSwapped.toggle()
        ThawHUD.show(
            symbol: isSwapped ? "arrow.left.arrow.right.circle.fill" : "arrow.left.arrow.right.circle",
            text: isSwapped ? "Swapped" : "Swapped back"
        )

        restoreOrder(order, sectionMap: sectionMap, snapshot: snapshot, appState: appState)
        return true
    }

    /// The slower pass that puts each group back in its own order.
    private func restoreOrder(
        _ order: [String: [String]],
        sectionMap: [String: String],
        snapshot: MenuBarLayoutSnapshot,
        appState: AppState
    ) {
        swapTask = Task { @MainActor [weak self, weak appState] in
            defer {
                if !Task.isCancelled {
                    self?.swapTargetOrder = nil
                }
            }
            guard let appState else { return }
            let applied = await appState.itemManager.applyProfileLayout(
                pinnedHidden: Set(snapshot.pinnedHiddenBundleIDs),
                pinnedAlwaysHidden: Set(snapshot.pinnedAlwaysHiddenBundleIDs),
                sectionOrder: order,
                itemSectionMap: sectionMap,
                itemOrder: order
            )
            guard let self, !Task.isCancelled else { return }
            guard applied else {
                ThawHUD.show(symbol: "exclamationmark.triangle", text: "Couldn’t finish reordering")
                return
            }
            // Converge only if the profile pass stalled; an already-matching bar needs no second animated reflow.
            let liveItems = await MenuBarItem.getMenuBarItems()
            let visibleOrder = order[MenuBarSectionName.visible.rawValue] ?? []
            if appState.itemManager.liveOrderMatches(
                visibleOrder,
                section: .visible,
                controller: appState.menuBarManager.sectionController,
                items: liveItems
            ) {
                self.diagLog.debug("swap: visible order already realized; skipping the converging apply")
            } else {
                appState.itemManager.scheduleSectionOrderApply(for: .visible)
            }
        }
    }

    /// Preserve each group's sequence; unhideable items stay after the arriving Visible group because macOS pins them right.
    static nonisolated func transmutedOrder(
        _ order: [String: [String]],
        canHide: (String) -> Bool
    ) -> [String: [String]] {
        let visibleKey = MenuBarSectionName.visible.rawValue
        let hiddenKey = MenuBarSectionName.hidden.rawValue
        let visible = order[visibleKey] ?? []
        let hidden = order[hiddenKey] ?? []
        var result = order
        result[visibleKey] = hidden + visible.filter { !canHide($0) }
        result[hiddenKey] = visible.filter(canHide)
        return result
    }
}
