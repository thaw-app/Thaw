//
//  PunktoEngineHost.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import PlatformRuntimeKit
import PunktoEngine
import ThawAXProvider

/// What the section context reports about the bar while the engine runs, as Thaw's context adapter
/// reports it to Thaw's engine.
protocol PunktoBarNotes: AnyObject {
    func noteRestrictionChange()
    func noteRevealHideTransition(active: Bool)
    func refreshLayoutAfterReveal()
}

/// Runs the order engine while the `UseOrderEngine` flag is on. It hides nothing (Punkto's hider still
/// assigns apps to sections); it places items around a reveal, as Thaw does, and applies the panel's order.
final class PunktoEngineHost: PunktoOrderDriving, PunktoBarNotes {
    /// How long quitting waits for the engine's last pass.
    static let stopTimeout = Duration.seconds(3)

    let engine: PunktoOrderEngine
    private let controller: RuntimeSectionController
    private let defaults: UserDefaults
    private let ownBundleID: String
    /// The Visible icon's and the Hidden divider's windows, once the divider exists.
    var controlItemWindows: () -> (visible: NSWindow?, hidden: NSWindow?) = { (nil, nil) }
    /// False while Thaw runs: Thaw writes the same order table.
    var mayStart: () -> Bool = { true }
    /// Makes MenuBarAgent read the engine's last write to the order table, through Punkto's own item.
    var nudgeMenuBar: () async -> Void = {}
    private var nudge: Task<Void, Never>?
    private var nudgeAgain = false
    private(set) var started = false
    private var stopped = false
    private var revealObservation: AnyCancellable?
    /// Watches for the user's ⌘-drags while the engine runs.
    private let dragWatch = PunktoDragWatch()

    /// `sectionController` is the one Punkto already hides through. The engine's saved state goes to a
    /// defaults suite named after `ownBundleID`.
    init(sectionController: RuntimeSectionController, defaults: UserDefaults, ownBundleID: String) {
        controller = sectionController
        self.defaults = defaults
        self.ownBundleID = ownBundleID
        // The engine reads the windows through this box, so the divider can plug in after it exists.
        let box = WindowsBox()
        engine = PunktoOrderEngine(configuration: .init(
            ownBundleID: ownBundleID,
            sectionController: sectionController,
            hiddenBundleIDs: { PunktoSettings.hidden(in: defaults) },
            usesNativeHiding: { PunktoSettings.hidingMethod(in: defaults) == .native },
            controlItemWindows: { box.read() }
        ))
        windowsBox = box
        box.read = { [weak self] in self?.controlItemWindows() ?? (nil, nil) }
        engine.onRequestMenuBarAgentPositionRefresh { [weak self] in self?.requestMenuBarAgentPositionRefresh() ?? false }
    }

    /// Arms a nudge and returns, as Thaw's status item does. One runs at a time, since two would put
    /// back each other's widened length; a request during one runs another after it, so every write
    /// is followed by a nudge.
    private func requestMenuBarAgentPositionRefresh() -> Bool {
        guard nudge == nil else {
            nudgeAgain = true
            return true
        }
        nudge = Task { [weak self] in
            repeat {
                self?.nudgeAgain = false
                await self?.nudgeMenuBar()
            } while self?.nudgeAgain == true
            self?.nudge = nil
        }
        return true
    }

    private final class WindowsBox {
        var read: () -> (visible: NSWindow?, hidden: NSWindow?) = { (nil, nil) }
    }

    private let windowsBox: WindowsBox

    /// The same wiring from the hider the model already has.
    convenience init(hider: PunktoHider, defaults: UserDefaults, ownBundleID: String) {
        self.init(sectionController: hider.sectionController, defaults: defaults, ownBundleID: ownBundleID)
    }

    /// Hooks the engine into the hider and its context. Only called with the flag on.
    func install(on hider: PunktoHider) {
        (controller.context as? PunktoSectionContext)?.order = self
        (controller.context as? PunktoSectionContext)?.barNotes = self
        hider.makeAssignment = { hiding, items in
            PunktoOrderPlan.assignment(hiding: hiding, items: items, choiceID: PunktoInventory.choiceIDs(for: items)) { item, section in
                RuntimeSectionController.canAssign(item, to: section, experimentalSystemItemHiding: false)
            }
        }
        hider.didAssign = { [weak self] items in self?.authorHiddenOrder(items) }
        revealObservation = controller.$revealedSection.sink { [weak self] section in
            self?.engine.noteRevealedSection(section)
        }
    }

    /// Starts the engine once, when both divider windows exist and Accessibility is granted: the
    /// engine reads the bar and the dividers' places from the first pass on.
    func startIfReady() {
        let windows = controlItemWindows()
        guard !started, mayStart(), windows.visible != nil, windows.hidden != nil, PunktoAccessibility.isGranted else { return }
        started = true
        let engine = engine
        dragWatch.began = { engine.userDragBegan() }
        dragWatch.ended = { engine.userDragEnded() }
        Task {
            await engine.start()
            guard !stopped else { return }
            dragWatch.start()
        }
    }

    /// Quitting: the engine stops writing once the apps are shown again. Bounded, since the pass in
    /// flight may be waiting on an app that doesn't answer.
    func stop() async {
        stopped = true
        dragWatch.stop()
        guard started else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            var resumed = false
            let finish = {
                guard !resumed else { return }
                resumed = true
                continuation.resume()
            }
            Task {
                await engine.stop()
                finish()
            }
            Task {
                try? await Task.sleep(for: Self.stopTimeout)
                finish()
            }
        }
    }

    // MARK: Section orders

    /// The panel's reorder, as the Layout editor's drop does it: both lists are recorded as section
    /// orders, then placed. The Hidden section waits for its reveal, as in Thaw.
    func applyPanelOrder(visible: [String], hidden: [String]) {
        // Every move needs the order file. Recording an order the bar can't follow would hide that.
        guard RuntimePositionStoreAdapter().positionsDomainIsAccessible() else {
            PunktoModel.log.notice("panel order not applied: no access to the menu bar's order file")
            return
        }
        let items = controller.context.currentLiveItems()
        let rowID = rowIDs(for: items)
        let hiddenItems = PunktoOrderPlan.sectionOrder(rows: hidden, items: items, rowID: rowID)
            .filter { controller.section(for: $0) == .hidden }
        let visibleRows = PunktoOrderPlan.sectionOrder(rows: visible, items: items, rowID: rowID)
            .filter { controller.section(for: $0) == .visible }
        // Punkto's own item has no row. Left out, it would follow its left neighbour when that one moves.
        let live = engine.visibleOrderItems(in: items.sorted { $0.bounds.minX < $1.bounds.minX })
        let byID = Dictionary((live + visibleRows).map { ($0.uniqueIdentifier, $0) }) { _, row in row }
        let visibleItems = PunktoOrderPlan.keepingPlaces(in: visibleRows.map(\.uniqueIdentifier), live: live.map(\.uniqueIdentifier))
            .compactMap { byID[$0] }
        if hiddenItems.count > 1 { engine.setSectionOrder(hiddenItems, for: .hidden) }
        if visibleRows.count > 1 { engine.setSectionOrder(visibleItems, for: .visible) }
    }

    /// After every assignment: the Hidden section's order is the one the panel keeps, so it survives
    /// the apps being hidden and shown. The Visible order is the bar's own.
    private func authorHiddenOrder(_ items: [MenuBarItem]) {
        let rows = PunktoOrderPlan.hiddenRows(
            order: PunktoSettings.hiddenOrder(in: defaults),
            hidden: PunktoSettings.hidden(in: defaults)
        )
        let ordered = PunktoOrderPlan.sectionOrder(rows: rows, items: items, rowID: rowIDs(for: items))
            .filter { controller.section(for: $0) == .hidden }
        let identifiers = ordered.map(\.uniqueIdentifier)
        guard identifiers.count > 1 else { return }
        let known = Set(identifiers)
        // The same order again would only make the engine place it a second time.
        guard (controller.sectionItemOrder[.hidden] ?? []).filter(known.contains) != identifiers else { return }
        engine.setSectionOrder(ordered, for: .hidden)
    }

    private func rowIDs(for items: [MenuBarItem]) -> (MenuBarItem) -> String? {
        let store = RuntimePositionStoreAdapter()
        let positions = store.positionsDomainIsAccessible() ? store.currentPositions() : [:]
        let own = ownBundleID
        return { item in
            PunktoOrderPlan.rowID(of: item, isOwn: { $0 == own }, systemKey: { system in
                store.resolveKey(for: system, existingKeys: Array(positions.keys), positions: positions, liveItems: items)
            })
        }
    }

    // MARK: PunktoOrderDriving

    func prepareReveal() { engine.prepareReveal() }
    func restoreRevealedOrder(revealing section: MenuBarSectionName) async { await engine.restoreRevealedOrder(revealing: section) }
    func reconcileBoundaries(revealing section: MenuBarSectionName) async { await engine.reconcileBoundaries(revealing: section) }
    func mirrorSectionOrder(_ identifiers: [String], for section: MenuBarSectionName) {
        engine.mirrorSectionOrder(identifiers, for: section)
    }

    func loadSavedSectionOrder() -> [MenuBarSectionName: [String]] { engine.loadSavedSectionOrder() }

    // MARK: PunktoBarNotes

    func noteRestrictionChange() { engine.noteRestrictionChange() }
    func noteRevealHideTransition(active: Bool) { engine.noteRevealHideTransition(active: active) }
    func refreshLayoutAfterReveal() { engine.refreshLayoutAfterReveal() }
}
