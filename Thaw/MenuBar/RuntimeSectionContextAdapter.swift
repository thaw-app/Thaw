//
//  RuntimeSectionContextAdapter.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel
import PlatformRuntimeKit
import ThawAXCore
import ThawAXProvider
import ThawCapture

@MainActor
final class RuntimeSectionContextAdapter: RuntimeSectionContext {
    private weak var itemManager: MenuBarItemManager?
    private(set) weak var menuBarManager: MenuBarManager?
    private weak var itemGroupManager: MenuBarItemGroupManager?
    private weak var nativeOverflowPresence: NativeOverflowPresence?
    private(set) weak var settings: AppSettings?

    /// The settings this component reads. MenuBarEngineConfiguration states
    /// why the engine holds this rather than AppState.
    private(set) var configuration: any MenuBarEngineConfiguration = AppSettings.engineDefaults
    let diagLog = DiagLog(category: "RuntimeSectionController")

    /// Captured at init so the PRK-facing context can answer menu-open queries
    /// without reaching through the item manager.
    private let menuOpenMonitor: MenuOpenMonitor
    private let onScreenItems: OnScreenItemSnapshot
    private let revealAttribution: RevealAttribution

    /// False from macOS 27.4, where the engine runs Native from its first pass whatever was stored.
    var isFullAvailable = HidingMethod.isFullAvailable

    init(
        itemManager: MenuBarItemManager,
        menuBarManager: MenuBarManager,
        itemGroupManager: MenuBarItemGroupManager,
        nativeOverflowPresence: NativeOverflowPresence,
        settings: AppSettings,
        revealAttribution: RevealAttribution
    ) {
        self.itemManager = itemManager
        self.menuBarManager = menuBarManager
        self.itemGroupManager = itemGroupManager
        self.nativeOverflowPresence = nativeOverflowPresence
        self.settings = settings
        self.revealAttribution = revealAttribution
        configuration = settings
        menuOpenMonitor = itemManager.menuOpenMonitor
        onScreenItems = itemManager.onScreenItemSnapshot
    }

    var enableExperimentalOverflowPrevention: Bool {
        configuration.enableExperimentalOverflowPrevention
    }

    var isAlwaysHiddenSectionEnabled: Bool {
        configuration.isAlwaysHiddenSectionEnabled
    }

    var revealFollowingEnabled: Bool {
        Defaults.bool(forKey: .enableExperimentalRevealSystemExtras)
    }

    var tempShowInterval: TimeInterval {
        configuration.tempShowInterval
    }

    var diagnosticsEnabled: Bool {
        return Defaults.bool(forKey: .diagnosticRestrictionSceneProbes)
    }

    func currentLiveItems() -> [MenuBarItem] {
        itemManager?.managedItems ?? []
    }

    func currentLiveItems(for section: MenuBarSectionName) -> [MenuBarItem] {
        itemManager?.managedItems(for: section) ?? []
    }

    func lastOnScreenMenuBarItems() -> [MenuBarItem] {
        onScreenItems.items
    }

    func requestCacheWalk() async {
        await itemManager?.cacheItemsRegardless(skipRecentMoveCheck: true)
    }

    func noteRestrictionChange() {
        itemManager?.noteRestrictionChange()
    }

    func isAnyMenuBarItemMenuOpen() async -> Bool {
        await menuOpenMonitor.isAnyMenuOpen()
    }

    /// How long the synchronous accessibility walk in freshMenuBarItems()
    /// may hold the main thread.
    ///
    /// The walk runs on the main actor with the event taps, so mouse input
    /// stalls system-wide while it waits. A healthy busy walk takes about 100 ms.
    private static let freshItemsBudget = Duration.milliseconds(150)

    /// The last walk that ran to completion, served when a later one runs out
    /// of time.
    private var lastCompleteMenuBarItems: [MenuBarItem]?

    func freshMenuBarItems() -> [MenuBarItem] {
        completeMenuBarItems() ?? currentLiveItems()
    }

    /// Nil until a walk has read every app in time. The kit then waits for the next cache pass, which
    /// runs off the main thread, instead of holding up mouse input for a slow app.
    func completeMenuBarItems() -> [MenuBarItem]? {
        let result = MenuBarItemAXProvider.enumerateMenuBarItems(
            option: [],
            deadline: .now + Self.freshItemsBudget
        )

        // Position-store items are recovered here too, or the controller would
        // read them as having left the bar.
        guard result.completed else {
            // The controller reads absence as departure, so never publish a
            // truncated walk; the last complete answer is the safe reading.
            if let lastCompleteMenuBarItems {
                diagLog.warning("freshMenuBarItems: walk incomplete, serving the last complete answer")
                return lastCompleteMenuBarItems
            }
            diagLog.warning("freshMenuBarItems: no complete answer yet, leaving the check for the next cache pass")
            return nil
        }

        // A mid-reveal walk can mint positional ids for MenuBarAgent extras; the
        // provider already restored them, so these are the identities the store resolves.
        let items = PositionStoreItemSource.recovering(result.items)
        lastCompleteMenuBarItems = items
        return items
    }

    func shouldDeferMenuBarMutation() -> Bool {
        menuBarManager?.barSettling.hold(for: .barMutation) != nil
    }

    func isThawBarShowing() -> Bool {
        menuBarManager?.thawBarPanelIfCreated?.currentSection != nil
    }

    func isMenuBarHiddenBySystem() -> Bool {
        menuBarManager?.isMenuBarHiddenBySystem ?? false
    }

    func activeMenuBarDisplayID() -> CGDirectDisplayID? {
        // Ask the window server: AppKit is wrong with "Displays have separate
        // Spaces" off and lags after a topology change. The bridge falls back
        // to the main display, so an unbacked id means mid-change.
        guard let displayID = Bridging.getActiveMenuBarDisplayID(),
              connectedDisplayIDs().contains(displayID)
        else {
            return nil
        }
        return displayID
    }

    func connectedDisplayIDs() -> Set<CGDirectDisplayID> {
        Set(NSScreen.screens.map(\.displayID))
    }

    func nativeOverflowObservation(on displayID: CGDirectDisplayID) async -> NativeOverflowObservation {
        await MenuBarItemAXProvider.nativeOverflowObservationConcurrent(on: displayID)
    }

    func restoreVisibleControlItemAfterRestrictionChange() {
        menuBarManager?
            .controlItem(withName: .visible)?
            .restoreVisibleIconAfterRestrictionChange()
    }

    func setRevealHideTransitionActive(_ active: Bool) {
        ResponseSignposts.agentTransition(active: active)
        menuBarManager?.setRevealHideTransitionActive(active)
    }

    func runPostRestrictionSceneProbes() {
        guard diagnosticsEnabled else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            await runSceneProbe(reason: "after-apply+0ms")
            try? await Task.sleep(for: .milliseconds(250))
            await runSceneProbe(reason: "after-apply+250ms")
            try? await Task.sleep(for: .milliseconds(750))
            await runSceneProbe(reason: "after-apply+1000ms")
        }
    }

    func mirrorSectionOrder(_ identifiers: [String], for section: MenuBarSectionName) {
        itemManager?.mirrorSectionOrderNow(identifiers, for: section)
    }

    func updateControlItemStates() {
        guard let menuBarManager else { return }
        menuBarManager.updateControlItemStates()
        // The engine calls this right after macOS's overflow appears or goes away.
        nativeOverflowPresence?.refresh(displays: connectedDisplayIDs(), from: menuBarManager.sectionController)
    }

    func scheduleNativeOverflowRebalance() {
        // The native overflow control appearing is something Thaw observed,
        // not a request to reorder: conceal at once, move nothing.
        itemManager?.scheduleOverflowRebalance(
            cause: .nativeOverflowChanged,
            reason: .externalChange,
            immediate: true
        )
    }

    func enableAlwaysHiddenSectionRevealIfNeeded() {
        guard let layout = settings?.layout else { return }
        if !layout.enableAlwaysHiddenSection {
            layout.enableAlwaysHiddenSection = true
        }
    }

    func loadSavedSectionOrder() -> [MenuBarSectionName: [String]] {
        guard let savedOrder = itemManager?.savedSectionOrder else { return [:] }
        return savedOrder.reduce(into: [:]) { result, entry in
            guard let section = MenuBarSectionName(rawValue: entry.key) else { return }
            result[section] = entry.value
        }
    }

    func currentGroupSet() -> MenuBarItemGroupSet {
        itemGroupManager?.groupSet ?? .empty
    }
}

extension RuntimeSectionContextAdapter {
    func synchronizeVisibleItemGeometry(revealing section: MenuBarSectionName) async {
        guard let itemManager else { return }
        await RevealTurns.restoreOrder(revealing: section, cause: revealAttribution.reconcileCause, on: itemManager)
    }

    func reconcileSectionOrderAfterRecovery(revealing section: MenuBarSectionName) async {
        guard let itemManager else { return }
        await RevealTurns.reconcileBoundaries(revealing: section, cause: revealAttribution.reconcileCause, on: itemManager)
    }

    func refreshLayoutAfterReveal() { RevealTurns.refreshLayout(on: itemManager) }

    func prepareRevealedOrder() {
        itemManager?.prepareReveal(cause: revealAttribution.preRevealCause)
    }

    /// The cache pass that publishes the on-screen items also records whether
    /// its walk read every owner.
    var completedLiveWalkGeneration: Int? {
        onScreenItems.completedWalkGeneration
    }

    /// An item no longer in the cache has no known owner, so any open menu holds it. One listed without its process is asked for by the process its app runs as.
    func isMenuOpen(forItem identifier: String) async -> Bool {
        let key = MenuBarItemTag.canonicalPersistentIdentifier(identifier)
        guard let itemManager, let item = itemManager.managedItems.first(where: {
            $0.canonicalIdentifier == key
        }) else {
            return await menuOpenMonitor.isAnyMenuOpen()
        }
        return await menuOpenMonitor.isMenuOpen(ownedBy: itemManager.menuPIDs(keepingShown: ItemOwnerLookup.resolving(item))) || itemManager.hasClickedPanel(of: item)
    }
}

extension Notification.Name {
    static let menuBarAgentPositionsDidChange = Notification.Name("menuBarAgentPositionsDidChange")

    /// A layout-bar container became (or stopped being) an active drop target.
    /// UserInfo: section (rawValue String), active (Bool).
    static let layoutBarDragTargetChanged = Notification.Name("layoutBarDragTargetChanged")
}
