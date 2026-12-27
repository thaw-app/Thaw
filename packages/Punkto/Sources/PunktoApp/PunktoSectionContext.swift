//
//  PunktoSectionContext.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit
import ThawAXProvider

/// What the kit's section controller needs, from Accessibility reads of the real bar. Punkto has one
/// hidden section and nothing else, so all of Thaw's own items, panels and reveal behavior answer "none".
final class PunktoSectionContext: RuntimeSectionContext {
    /// How long the synchronous walk in freshMenuBarItems() may hold the main thread.
    private static let freshItemsBudget = Duration.milliseconds(150)

    /// The order engine, while it is on. The order hooks below go to it; without it they do nothing.
    weak var order: (any PunktoOrderDriving)?
    /// Where restriction changes, reveal transitions and layout refreshes go while the engine is on.
    weak var barNotes: (any PunktoBarNotes)?

    private(set) var items: [MenuBarItem] = []
    /// Runs after a read replaces `items`.
    var didRead: (() -> Void)?
    private var lastCompleteMenuBarItems: [MenuBarItem]?
    private var walks = 0
    private var completedWalks: Int?
    private let walk: @Sendable () async -> [MenuBarItem]

    init(walk: @escaping @Sendable () async -> [MenuBarItem] = { await MenuBarItemAXProvider.menuBarItemsConcurrent(option: []) }) {
        self.walk = walk
    }

    private lazy var menuOpenMonitor = MenuOpenMonitor(
        onScreenItems: { [weak self] in self?.items.filter(\.isOnScreen) ?? [] },
        measuredBarHeight: { WindowInfo.menuBarWindow(for: $0)?.bounds.height }
    )

    var experimentalSystemItemHiding: Bool { PunktoSettings.hidingMethod(in: .standard).hidesAppleItems }
    var enableExperimentalOverflowPrevention: Bool { false }
    var isAlwaysHiddenSectionEnabled: Bool { false }
    var revealFollowingEnabled: Bool { false }
    var tempShowInterval: TimeInterval { 15 }
    var diagnosticsEnabled: Bool { false }
    var completedLiveWalkGeneration: Int? { completedWalks }

    func currentLiveItems() -> [MenuBarItem] {
        items
    }

    func currentLiveItems(for section: MenuBarSectionName) -> [MenuBarItem] {
        section == .visible ? items : []
    }

    func lastOnScreenMenuBarItems() -> [MenuBarItem] {
        items.filter(\.isOnScreen)
    }

    /// Reads the bar again, off the main thread, and keeps what it found. A cancelled or failed read
    /// keeps the last one.
    func requestCacheWalk() async {
        walks += 1
        let generation = walks
        let walked = await walk()
        // A cancelled or unavailable walk returns no items, and the bar is never empty. Walks overlap,
        // so one that started earlier may end later; it must not replace a newer read.
        guard !Task.isCancelled, !walked.isEmpty, generation > (completedWalks ?? 0) else { return }
        items = PositionStoreItemSource.recovering(walked)
        lastCompleteMenuBarItems = items
        completedWalks = generation
        didRead?()
    }

    func noteRestrictionChange() { barNotes?.noteRestrictionChange() }

    func isAnyMenuBarItemMenuOpen() async -> Bool {
        await menuOpenMonitor.isAnyMenuOpen()
    }

    func isMenuOpen(forItem identifier: String) async -> Bool {
        let key = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
        guard let item = items.first(where: { $0.canonicalIdentifier == key }) else {
            return await menuOpenMonitor.isAnyMenuOpen()
        }
        return await menuOpenMonitor.isMenuOpen(ownedBy: Set([item.ownerPID] + [item.sourcePID].compactMap(\.self)))
    }

    func freshMenuBarItems() -> [MenuBarItem] {
        let result = MenuBarItemAXProvider.enumerateMenuBarItems(option: [], deadline: .now + Self.freshItemsBudget)
        // The controller reads absence as departure, so a truncated walk is never published.
        guard result.completed else {
            if let lastCompleteMenuBarItems { return lastCompleteMenuBarItems }
            let full = PositionStoreItemSource.recovering(MenuBarItemAXProvider.menuBarItems(option: []))
            lastCompleteMenuBarItems = full
            return full
        }
        let fresh = PositionStoreItemSource.recovering(result.items)
        lastCompleteMenuBarItems = fresh
        return fresh
    }

    func shouldDeferMenuBarMutation() -> Bool { false }
    func isThawBarShowing() -> Bool { false }
    func isMenuBarHiddenBySystem() -> Bool { false }

    func activeMenuBarDisplayID() -> CGDirectDisplayID? {
        guard let displayID = Bridging.getActiveMenuBarDisplayID(), connectedDisplayIDs().contains(displayID) else {
            return nil
        }
        return displayID
    }

    func connectedDisplayIDs() -> Set<CGDirectDisplayID> {
        Set(NSScreen.screens.compactMap { $0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID })
    }

    func nativeOverflowObservation(on displayID: CGDirectDisplayID) async -> NativeOverflowObservation {
        await MenuBarItemAXProvider.nativeOverflowObservationConcurrent(on: displayID)
    }

    func restoreVisibleControlItemAfterRestrictionChange() {}
    func setRevealHideTransitionActive(_ active: Bool) { barNotes?.noteRevealHideTransition(active: active) }
    func refreshLayoutAfterReveal() { barNotes?.refreshLayoutAfterReveal() }
    func runPostRestrictionSceneProbes() {}
    func synchronizeVisibleItemGeometry(revealing section: MenuBarSectionName) async {
        await order?.restoreRevealedOrder(revealing: section)
    }

    func reconcileSectionOrderAfterRecovery(revealing section: MenuBarSectionName) async {
        await order?.reconcileBoundaries(revealing: section)
    }

    func prepareRevealedOrder() { order?.prepareReveal() }
    func mirrorSectionOrder(_ identifiers: [String], for section: MenuBarSectionName) {
        order?.mirrorSectionOrder(identifiers, for: section)
    }

    func updateControlItemStates() {}
    func scheduleNativeOverflowRebalance() {}
    func enableAlwaysHiddenSectionRevealIfNeeded() {}
    func loadSavedSectionOrder() -> [MenuBarSectionName: [String]] { order?.loadSavedSectionOrder() ?? [:] }
    func currentGroupSet() -> MenuBarItemGroupSet { .empty }
}
