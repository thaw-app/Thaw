//
//  PunktoEngine.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit

/// The vendored order engine's only public surface (Vendored/ and Seams/ are internal); compile-checked only, see VENDORED.md.
/// Punkto owns the status items and section controller; this runs the reveal passes and section orders as Thaw's repair turns.
@MainActor
public final class PunktoOrderEngine {
    /// What the engine takes from Punkto's real state. Everything is read when the engine asks, so
    /// it never holds a copy that can go stale.
    public struct Configuration {
        public var ownBundleID: String
        /// Where the engine keeps saved section order, known identifiers and failure ledgers.
        /// Nil opens the suite named for the own bundle ID, never the app's standard defaults.
        public var defaults: UserDefaults?
        public var sectionController: RuntimeSectionController?
        public var hiddenBundleIDs: () -> Set<String>
        public var usesNativeHiding: () -> Bool
        /// The Visible icon's and the Hidden divider's windows; either may be nil.
        public var controlItemWindows: () -> (visible: NSWindow?, hidden: NSWindow?)

        public init(
            ownBundleID: String,
            defaults: UserDefaults? = nil,
            sectionController: RuntimeSectionController? = nil,
            hiddenBundleIDs: @escaping () -> Set<String> = { [] },
            usesNativeHiding: @escaping () -> Bool = { false },
            controlItemWindows: @escaping () -> (visible: NSWindow?, hidden: NSWindow?) = { (nil, nil) }
        ) {
            self.ownBundleID = ownBundleID
            self.defaults = defaults
            self.sectionController = sectionController
            self.hiddenBundleIDs = hiddenBundleIDs
            self.usesNativeHiding = usesNativeHiding
            self.controlItemWindows = controlItemWindows
        }
    }

    /// Internal, not private, so the tests can check what the calls before `start` leave alone.
    let state: AppState
    private let attribution = RevealAttribution()
    private var isQuitting = false
    private(set) var postDragCacheTask: Task<Void, Never>?

    /// The suite the engine keeps its saved state in when `Configuration.defaults` is nil, so
    /// readers outside the package, such as the menu bar provider, see the same section order.
    public nonisolated static func defaults(forOwnBundleID own: String?) -> UserDefaults {
        AppState.makeDefaults(forOwnBundleID: own)
    }

    public init(configuration: Configuration) {
        state = AppState(
            defaults: configuration.defaults ?? AppState.makeDefaults(forOwnBundleID: configuration.ownBundleID),
            ownBundleID: configuration.ownBundleID,
            sectionController: configuration.sectionController,
            hiddenBundleIDs: configuration.hiddenBundleIDs,
            usesNativeHiding: configuration.usesNativeHiding,
            controlWindows: {
                let windows = configuration.controlItemWindows()
                return AppState.ControlWindows(visible: windows.visible, hidden: windows.hidden)
            }
        )
    }

    /// Hands the engine the kit's controller, the one Punkto already builds for hiding.
    public func attach(sectionController: RuntimeSectionController) {
        state.sectionController = sectionController
    }

    /// Called after every write of the order table, so MenuBarAgent reads it: the handler arms a nudge
    /// of Punkto's own status item and returns at once, answering whether one was armed. The engine
    /// doesn't call it while a reveal or hide is still reflowing.
    public func onRequestMenuBarAgentPositionRefresh(_ handler: @escaping @MainActor () -> Bool) {
        state.onRequestMenuBarAgentPositionRefresh = handler
    }

    /// Loads persisted state and starts the engine's observers and cache cycle, in the order Thaw's
    /// bootstrap does. Nothing once Punkto is quitting.
    public func start() async {
        guard !isQuitting else { return }
        state.barSettlingObservers.observe(revealedSections: state.menuBarManager.revealedSectionChanges)
        state.installItemManagerHost()
        await state.itemManager.performSetup(
            configuration: state.settings,
            itemGroupManager: state.itemGroupManager,
            navigationState: state.navigationState
        )
        state.barSettlingObservers.observe(
            displayInvalidations: NotificationCenter.default
                .publisher(for: NSApplication.didChangeScreenParametersNotification)
                .map { _ in }
        )
    }

    /// The kit tore its restriction down and rebuilt it, so macOS reflows the whole bar: the engine
    /// holds its reorders and repairs the bar once it settles. Nothing before `start`.
    public func noteRestrictionChange() {
        guard state.itemManager.isStarted else { return }
        state.itemManager.noteRestrictionChange()
    }

    /// The kit started or finished laying out a reveal or hide; nudges and structural passes wait for the end.
    public func noteRevealHideTransition(active: Bool) {
        state.menuBarManager.setRevealHideTransitionActive(active)
    }

    /// The kit's request to lay a settled reveal out again. Nothing before `start`.
    public func refreshLayoutAfterReveal() {
        guard state.itemManager.isStarted else { return }
        RevealTurns.refreshLayout(on: state.itemManager)
    }

    /// Tells the engine which section is revealed (nil when hidden), for the cause accounting.
    public func noteRevealedSection(_ section: MenuBarSectionName?) {
        attribution.noteRevealedSection(section)
    }

    /// Pins the saved order just before the kit reveals a section.
    public func prepareReveal() {
        state.itemManager.prepareReveal(cause: attribution.preRevealCause)
    }

    /// Puts the revealed section back in its saved order, once the bar has settled.
    public func restoreRevealedOrder(revealing section: MenuBarSectionName) async {
        await RevealTurns.restoreOrder(revealing: section, cause: attribution.reconcileCause, on: state.itemManager)
    }

    /// Moves items that ended on the wrong side of a divider back.
    public func reconcileBoundaries(revealing section: MenuBarSectionName) async {
        await RevealTurns.reconcileBoundaries(revealing: section, cause: attribution.reconcileCause, on: state.itemManager)
    }

    /// The order the engine saved for each section, as Thaw's context hands it to the kit.
    public func loadSavedSectionOrder() -> [MenuBarSectionName: [String]] {
        state.itemManager.savedSectionOrder.reduce(into: [:]) { result, entry in
            guard let section = MenuBarSectionName(rawValue: entry.key) else { return }
            result[section] = entry.value
        }
    }

    /// Records what the kit persisted, so the engine reads fresh data before the next cache pass.
    public func mirrorSectionOrder(_ identifiers: [String], for section: MenuBarSectionName) {
        state.itemManager.mirrorSectionOrderNow(identifiers, for: section)
    }

    /// The items of `items` the engine keeps in the Visible order, Punkto's own among them. It adds
    /// the ones a Visible order leaves out, each after its left neighbour on the bar.
    public func visibleOrderItems(in items: [MenuBarModel.MenuBarItem]) -> [MenuBarModel.MenuBarItem] {
        let kept = Set(VisibleOrderCompletion.liveVisibleIdentifiers(
            in: items,
            controller: state.menuBarManager.sectionController,
            experimentalSystemItemHiding: state.settings.enableExperimentalSystemItemHiding
        ))
        return items.filter { kept.contains($0.uniqueIdentifier) }
    }

    /// Commits an order the user authored for one section, as Thaw's Layout editor does on a drop:
    /// record it with the kit, then place it on the bar (a concealed section waits for its reveal).
    public func setSectionOrder(_ items: [MenuBarModel.MenuBarItem], for section: MenuBarSectionName) {
        guard let runtime = state.sectionController else { return }
        let itemManager = state.itemManager
        let controller = state.menuBarManager.sectionController
        runtime.setSectionOrder(from: items, for: section)
        ExplicitLayoutEdit.perform {
            itemManager.scheduleSectionOrderApply(for: section)
            Task { @MainActor in
                if section != .visible, runtime.revealedSection == section {
                    guard let hold = await itemManager.repairs.enterForUserEdit() else { return }
                    await itemManager.applySectionItemOrder(
                        sections: [section],
                        controller: controller,
                        whileRevealing: section,
                        reason: .userReorder,
                        permit: StoreWritePermit(hold)
                    )
                    itemManager.repairs.leave(hold)
                }
                await itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
            }
        }
    }

    /// The user started ⌘-dragging a menu bar item. Automatic passes stand down until it ends, so
    /// none can undo the drop, as Thaw's event monitor arranges.
    public func userDragBegan() {
        guard !isQuitting, !state.isDraggingMenuBarItem else { return }
        state.isDraggingMenuBarItem = true
        // Punkto can't tell which item was grabbed, which leaves every item that crosses a divider eligible.
        state.itemManager.dragMembership.dragStarted(pressing: nil)
        state.itemManager.repairs.interruptAutomaticWork(by: .userDragStarted)
    }

    /// The ⌘-drag ended: the user's placement wins, and the engine reads the bar once it settles.
    public func userDragEnded() {
        guard !isQuitting, state.isDraggingMenuBarItem else { return }
        state.isDraggingMenuBarItem = false
        let itemManager = state.itemManager
        itemManager.noteUserMenuBarDragEnded()
        itemManager.recordExternalMoveOperation()
        postDragCacheTask?.cancel()
        postDragCacheTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            await itemManager.cacheItemsRegardless(skipRecentMoveCheck: true)
        }
    }

    /// Discards unfinished drag reads before showing all items changes the bar.
    public func prepareForQuit() {
        isQuitting = true
        postDragCacheTask?.cancel()
        postDragCacheTask = nil
        let itemManager = state.itemManager
        itemManager.manualMembershipTask?.cancel()
        // Keep the membership handle and any active drag hold blocking structural writes.
        if let normalization = itemManager.structuralNormalizationTask {
            normalization.cancel()
            itemManager.repairs.withdraw(.structuralNormalization)
        }
        itemManager.dragMembership.clear()
    }

    /// Quiets the engine before Punkto quits: cancels what is queued, waits for the pass in flight, and
    /// keeps the repair lane taken, so nothing writes the order table once every app is shown again.
    public func stop() async {
        prepareForQuit()
        let itemManager = state.itemManager
        itemManager.initialCacheTask?.cancel()
        itemManager.cancelPendingSectionOrderApply()
        // Never left: the process is on its way out.
        _ = await itemManager.repairs.enterForUserEdit()
    }
}

/// Thaw's watch of apps starting and quitting, for Punkto's hider: NSWorkspace's own notices skip
/// apps without a Dock icon, which most menu bar apps are.
@MainActor
public final class PunktoRunningApps {
    private let watch: RunningApplicationsWatch

    public init(onChange: @escaping @MainActor (_ launched: [NSRunningApplication], _ terminated: [NSRunningApplication]) -> Void) {
        watch = RunningApplicationsWatch { onChange($0.launched, $0.terminated) }
    }
}
