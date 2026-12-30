//
//  MenuBarItemManager+RevealRoom.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawAXProvider

/// On a full bar macOS would fold the opened item behind its arrow, so every Visible app Thaw may hide is switched off first.
/// A pick sized from the measured free room still let macOS fold the item.
@MainActor
final class OverflowRevealRoom: OverflowPassPart {
    var added = Set<String>()
    /// What the item `added` last made room for needs.
    var need: CGFloat = 0
    var restore: Task<Void, Never>?
    var held: [Held] = []
    /// Free room when the bar was last whole, for while its own reading is wrong; see CoveredBar.
    var knownFree: CGFloat?
    /// Set while CoveredBar hands the room back itself.
    var isOwnedByCover = false

    struct Held {
        let item: MenuBarItem
        let start: ContinuousClock.Instant
        /// Nil while the click that shows it is under way.
        var ended: SuspendingClock.Instant?
        var hold: RevealRoomHold
    }

    func blocks(_ reason: LayoutChangeReason) -> Bool {
        (!added.isEmpty || isOwnedByCover) && (reason == .externalChange || reason == .userReorder)
    }

    /// Overflow turned off must not strand the apps that made room.
    var survivesReset: Bool {
        !added.isEmpty || isOwnedByCover
    }

    /// CoveredBar shows one app after another, and the next can need more than was made for the last.
    func hasRoom(for need: CGFloat) -> Bool {
        !added.isEmpty && (!isOwnedByCover || need <= self.need)
    }

    /// `knownFree` is from before the apps in `added` gave up their room. `widths` is by app.
    func knownFree(widths: [String: CGFloat]) -> CGFloat? {
        knownFree.map { Set(added.map(FoldedAbsentees.namespace)).reduce($0) { $0 + (widths[$1] ?? 0) } }
    }

    func cancelTasks() {
        restore?.cancel()
    }
}

/// The windows on screen before an item was clicked, to tell what the click opened.
@MainActor
final class ClickedItemWindows: OverflowPassPart {
    var before: [String: Set<CGWindowID>] = [:]
    var clicked: [String: ContinuousClock.Instant] = [:]

    var survivesReset: Bool {
        true
    }
}

extension MenuBarItemManager {
    var overflowRevealRoom: OverflowRevealRoom {
        overflowPassState.part()
    }

    /// Native hiding only: nothing else waits on what a click opened.
    func noteWindowsBeforeClick(on item: MenuBarItem, controller: any MenuBarSectionControlling) {
        guard host.isNativeHidingActive() else { return }
        let store: ClickedItemWindows = overflowPassState.part()
        let isConcealed = controller.concealmentCheck()
        // A reading for an item that is hidden now is from an earlier showing, and would count every window since as the click's.
        let shown = Set(managedItems.filter { !isConcealed($0) }.map(\.canonicalIdentifier))
        store.before = store.before.filter { shown.contains($0.key) }
        // On the bar with nothing covering it, the item can still have open what an earlier click opened.
        let mayBeOpen = !isConcealed(item) && coveredBar?.cover?.isClear != false
        let earlier = mayBeOpen ? store.before[item.canonicalIdentifier] : nil
        store.before[item.canonicalIdentifier] = earlier ?? Set(Bridging.getWindowList(option: .onScreen))
        store.clicked[item.canonicalIdentifier] = .now
    }

    /// Room still held for an earlier click is kept for this one. Native hiding only.
    func makeRoomForReveal(of item: MenuBarItem, controller: any MenuBarSectionControlling) async {
        let store = overflowRevealRoom
        guard host.isNativeHidingActive() else { return }
        let need = revealWidth(of: item)
        guard !store.hasRoom(for: need) else { return holdRevealRoom(for: item, controller: controller) }
        guard let screen = NSScreen.screens.first(where: { $0.displayID == Bridging.activeMenuBarDisplayID })
        else { return }
        let app = item.tag.namespace.description
        let capacity = MenuBarCapacitySnapshot.capture(on: screen, items: MenuBarSection.Name.allCases.flatMap { itemCache[$0] })
        guard let entries = await LiveMenuBarCaptureReader().drawnBarOnDisplay(CGDisplayBounds(screen.displayID)) else { return }
        // Another click or an overflow pass can have changed either during the read.
        guard !store.hasRoom(for: need) else { return holdRevealRoom(for: item, controller: controller) }
        let concealed = controller.overflowHiddenIdentifiers
        let arrowUp = entries.contains(where: \.isOverflowIndicator)
        // Apps handed back a moment ago are not all drawn yet, and their old places look free.
        let returning = overflowReturningUndrawn
        // By the saved section: the cache files an app handed back since the last read under Hidden.
        let onBar = managedItems.filter { visible in
            !visible.isControlItem && !visible.tag.isTransientIndicator && !isUnhideable(visible, among: overflowUnhideableApps())
                && controller.authoredSection(for: visible.uniqueIdentifier) == .visible
        }
        // Switching off one that shares the clicked app's switch would take the clicked app with it.
        let companions = Set(SharedSwitchReveals.companions(of: item, among: onBar, appPath: host.appPath).map { FoldedAbsentees.namespace(of: $0.uniqueIdentifier) })
        let widths = Dictionary(grouping: onBar) { FoldedAbsentees.namespace(of: $0.canonicalIdentifier) }
            .mapValues { $0.reduce(CGFloat.zero) { $0 + $1.bounds.width + OverflowSlackCheck.gapPerItem } }
        let free = if let known = store.knownFree(widths: widths) { known } else { arrowUp || !returning.isEmpty ? 0 : OverflowSlackCheck.freeRoom(
            drawn: entries.map(\.frame), laneLeadingEdge: OverflowSlackCheck.laneLeadingEdge(capacity)
        ) ?? 0 }
        let added = RevealRoomPlan.switchedOff(
            drawnVisible: (onBar.map(\.uniqueIdentifier) + returning.sorted()).filter { !companions.contains(FoldedAbsentees.namespace(of: $0)) },
            authoredVisible: (controller.sectionItemOrder[.visible] ?? []) + itemCache[.visible].map(\.uniqueIdentifier),
            clickedApp: app,
            concealed: concealed,
            room: .init(
                need: need,
                free: free,
                arrowUp: arrowUp && store.knownFree == nil,
                widths: arrowUp ? [:] : widths,
                // Returning items leave the measured room uncertain, and then one app may not be enough.
                isRoomCertain: returning.isEmpty
            ),
            leavingFirst: HiddenWhenFull.apps()
        )
        let freed = free + onBar.filter { added.contains(MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier)) }
            .reduce(CGFloat.zero) { $0 + $1.bounds.width + OverflowSlackCheck.gapPerItem }
        store.need = need
        guard !added.isEmpty else {
            MenuBarItemManager.diagLog.debug("reveal room: \(item.logString) needs \(need) pt, \(free) pt free; nothing to switch off")
            return
        }
        store.added.formUnion(added)
        setOverflowHidden(concealed.union(added), controller: controller)
        MenuBarItemManager.diagLog.info(
            "reveal room: \(item.logString) needs \(need) pt, \(free) pt free\(arrowUp ? " (arrow up)" : ""); switched off \(added.sorted()) for \(freed - free) pt"
        )
        holdRevealRoom(for: item, controller: controller)
    }

    func fits(_ item: MenuBarItem, inFree free: CGFloat) -> Bool {
        revealWidth(of: item) <= free
    }

    /// The app is switched on whole, and the cache can lack some items of an app saved in Visible.
    private func revealWidth(of item: MenuBarItem) -> CGFloat {
        let app = item.tag.namespace.description
        var keys = Set(managedItems.filter { $0.tag.namespace == item.tag.namespace }.map(\.canonicalIdentifier))
        if isOutForNow(item.uniqueIdentifier) {
            let saved = sectionController?.sectionItemOrder[.visible] ?? []
            keys.formUnion(saved.filter { FoldedAbsentees.namespace(of: $0) == app }.map(MenuBarItemTag.canonicalPersistentIdentifier))
        }
        if keys.isEmpty { keys = [item.canonicalIdentifier] }
        return keys.reduce(CGFloat.zero) { $0 + overflowChargedWidth($1) + OverflowSlackCheck.gapPerItem } + OverflowReturnHysteresis.margin
    }

    /// There it moves none of the others.
    func comesOutLeft(_ item: MenuBarItem) -> Bool {
        guard sectionController?.authoredSection(for: item.uniqueIdentifier) == .visible else { return true }
        let app = item.tag.namespace.description
        return isOutForNow(item.uniqueIdentifier) && !overflowRevealRoom.added.contains { FoldedAbsentees.namespace(of: $0) == app }
    }

    /// Handing the room back later then finds the rows in place.
    func prepareRevealRoomReturn() async {
        await seatRowsBeforeReturn(ofApps: Set(overflowRevealRoom.added.map(FoldedAbsentees.namespace)))
    }

    func returnRevealRoomNow(controller: any MenuBarSectionControlling) async {
        let store = overflowRevealRoom
        store.restore?.cancel()
        store.restore = nil
        store.held = []
        store.isOwnedByCover = false
        let added = store.added
        guard !added.isEmpty else { return }
        await seatRowsBeforeReturn(ofApps: Set(added.map(FoldedAbsentees.namespace)))
        // A click or the cover took the room over during that wait, and returns it itself.
        guard store.held.isEmpty, !store.isOwnedByCover else { return }
        store.added = []
        setOverflowHidden(controller.overflowHiddenIdentifiers.subtracting(added), controller: controller)
    }

    /// The room goes back once the clicked item is done with. `isClickOver` is for an item opened a while ago.
    func handRevealRoom(to item: MenuBarItem, controller: any MenuBarSectionControlling, isClickOver: Bool = false) {
        let store = overflowRevealRoom
        store.isOwnedByCover = false
        guard !store.added.isEmpty else { return }
        holdRevealRoom(for: item, controller: controller)
        if isClickOver { revealRoomClickDidEnd(item) }
    }

    /// From here on, the item is done with once nothing it opened is open any more.
    func revealRoomClickDidEnd(_ item: MenuBarItem) {
        let store = overflowRevealRoom
        guard let index = store.held.firstIndex(where: { $0.item.uniqueIdentifier == item.uniqueIdentifier }) else { return }
        store.held[index].ended = .now
    }

    /// Beside a notch the bar, and each icon on it, is taller than a status bar is thick.
    var tallestMenuBar: CGFloat {
        NSScreen.screens.map { $0.getMenuBarHeight() ?? $0.menuBarHeightFallback }.max() ?? NSStatusBar.system.thickness
    }

    /// For the question an item's own hide timer asks. Only a window that came since the item was clicked counts,
    /// so an item that was shown without a click, or whose app keeps a window up, is not held. Native hiding only.
    func hasClickedPanel(of item: MenuBarItem) -> Bool {
        let item = ItemOwnerLookup.resolving(item)
        let store: ClickedItemWindows = overflowPassState.part()
        // The app's settings or main window can stay open for hours.
        guard let clicked = store.clicked[item.canonicalIdentifier], clicked.duration(to: .now) < RevealRoomHold.longest else { return false }
        return host.isNativeHidingActive() && hasPanel(of: item, sinceClickOnly: true)
    }

    /// A window of the item's app that is no menu and came since the item was clicked.
    /// Without a reading from before the click, one above the ordinary windows counts, unless `sinceClickOnly`.
    func hasPanel(of item: MenuBarItem, sinceClickOnly: Bool = false) -> Bool {
        let owners = menuPIDs(keepingShown: item)
        let store: ClickedItemWindows = overflowPassState.part()
        let before = store.before[item.canonicalIdentifier]
        guard before != nil || !sinceClickOnly else { return false }
        let barHeight = tallestMenuBar
        // Read only for a window that came since: an app can draw what it opens from a helper process.
        var appPath: String?
        var isPathRead = false
        for window in WindowInfo.createWindows(option: .onScreen) {
            let isNew = before.map { !$0.contains(window.windowID) }
            guard ClickedItemDone.isOpened(layer: window.layer, height: window.bounds.height, barHeight: barHeight, isNew: isNew) else { continue }
            if owners.contains(window.ownerPID) { return true }
            guard isNew == true else { continue }
            if !isPathRead { (appPath, isPathRead) = (host.appPath(item), true) }
            let ownerPath = NSRunningApplication(processIdentifier: window.ownerPID)?.bundleURL.flatMap(SharedSwitchReveals.outermostAppPath(containing:))
            if let appPath, ownerPath == appPath { return true }
        }
        return false
    }

    /// CoveredBar gives the clicked item's room back itself.
    func takeBackRevealRoom() {
        let store = overflowRevealRoom
        store.restore?.cancel()
        store.restore = nil
        store.held = []
        store.isOwnedByCover = true
    }

    private func holdRevealRoom(for item: MenuBarItem, controller: any MenuBarSectionControlling) {
        let store = overflowRevealRoom
        store.restore?.cancel()
        guard !store.isOwnedByCover else { return }
        // Read now: the reveal that follows would make a hidden item look like one that is always shown.
        let hidesAgain = controller.authoredSection(for: item.uniqueIdentifier) != .visible
            || ItemConcealment.isConcealed(item.uniqueIdentifier, in: controller.overflowHiddenIdentifiers)
        store.held.removeAll { $0.item.uniqueIdentifier == item.uniqueIdentifier }
        store.held.append(.init(item: item, start: .now, hold: RevealRoomHold(hidesAgain: hidesAgain)))
        store.restore = Task { [weak self] in
            await self?.returnRevealRoom(controller: controller)
        }
    }

    private func returnRevealRoom(controller: any MenuBarSectionControlling) async {
        while !overflowRevealRoom.held.isEmpty {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            // Only its own menu keeps an item's room: a window of another app that never closes must not.
            var open = Set<String>()
            for held in overflowRevealRoom.held where await menuOpenMonitor.isMenuOpen(ownedBy: menuPIDs(keepingShown: held.item)) {
                open.insert(held.item.uniqueIdentifier)
            }
            guard !Task.isCancelled else { return }
            overflowRevealRoom.held = overflowRevealRoom.held.compactMap { held in
                var held = held
                let identifier = held.item.uniqueIdentifier
                let isConcealed = controller.isEffectivelyConcealed(held.item)
                let isHeldShown = !HeldItemReveals.mayConceal(identifier, holds: .current)
                let isOpen = open.contains(identifier)
                // Read only where it decides: once the click is over, for an item on the bar with no menu open.
                let hasWindow = held.ended != nil && !isConcealed && !isOpen && hasPanel(of: held.item)
                let isOver = held.hold.isOver(
                    isConcealed: isConcealed,
                    isMenuOpen: isOpen,
                    hasWindow: hasWindow,
                    isHeldShown: isHeldShown,
                    after: held.start.duration(to: .now),
                    sinceClick: held.ended?.duration(to: .now)
                )
                // Hiding it would switch its app off under another of its items that is on its way out.
                let isSiblingComing = overflowRevealRoom.held.contains { $0.ended == nil && $0.item.tag.namespace == held.item.tag.namespace && $0.item.uniqueIdentifier != identifier }
                // Still on the bar, it would be folded behind macOS's arrow once the others are back. Never under what it has open.
                if isOver, !isConcealed, !isOpen, !hasWindow, held.hold.hidesAgain, !isHeldShown, !isSiblingComing {
                    controller.concealTemporarilyRevealedItemUnlessHeld(identifier)
                }
                return isOver ? nil : held
            }
        }
        let store = overflowRevealRoom
        let added = store.added
        await waitForRoom(for: added, controller: controller)
        await seatRowsBeforeReturn(ofApps: Set(added.map(FoldedAbsentees.namespace)))
        // A click during that wait took the room over.
        guard !Task.isCancelled else { return }
        store.added = []
        store.restore = nil
        setOverflowHidden(controller.overflowHiddenIdentifiers.subtracting(added), controller: controller)
        MenuBarItemManager.diagLog.info("reveal room: every clicked item is done with it; returning \(added.sorted())")
        scheduleOverflowRebalance(cause: .nativeOverflowChanged, reason: .externalChange, immediate: true)
    }

    /// macOS draws an app by the rows it last read.
    private func seatRowsBeforeReturn(ofApps apps: Set<String>) async {
        repairs.request(.preRevealOrder, cause: .nativeOverflowChanged)
        let nothingToRead: () async -> Bool? = { nil }
        let wrote = await RepairTurn.run(.preRevealOrder, priority: .user, on: repairs, read: nothingToRead) { _, permit in
            self.isUserArrangingMenuBar ? 0 : self.seatVisibleRows(ofApps: apps, permit: permit)
        }
        if (wrote ?? 0) > 0 {
            try? await Task.sleep(for: Self.rowWriteSettle)
        }
    }
}

nonisolated struct RevealRoomHold {
    /// In case the item is never hidden again.
    static let longest: Duration = .seconds(120)
    static let longestWithMenu: Duration = .seconds(1800)
    /// A reveal that has not taken by now has nothing to wait for.
    static let revealLimit: Duration = .seconds(10)
    /// For an item that was never hidden.
    static let openLimit: Duration = .seconds(3)

    /// False for a Visible item macOS had folded: nothing hides it again, so its menu closing ends the hold.
    let hidesAgain: Bool
    private var wasShown = false
    private var done = ClickedItemDone()

    init(hidesAgain: Bool) {
        self.hidesAgain = hidesAgain
    }

    /// `isHeldShown` is for an item a module keeps on the bar: nothing hides that one again either.
    /// `sinceClick` is nil while the click is under way, and then only the item being hidden again ends the hold.
    mutating func isOver(isConcealed: Bool, isMenuOpen: Bool, hasWindow: Bool = false, isHeldShown: Bool = false, after elapsed: Duration, sinceClick: Duration? = nil) -> Bool {
        if elapsed >= (isMenuOpen ? Self.longestWithMenu : Self.longest) { return true }
        if isConcealed { return wasShown || elapsed > Self.revealLimit }
        wasShown = true
        if !hidesAgain || isHeldShown { return !isMenuOpen && elapsed > Self.openLimit }
        guard let sinceClick else { return false }
        return done.isDone(isMenuOpen: isMenuOpen, hasWindow: hasWindow, after: sinceClick)
    }
}

/// One rule for every wait on a clicked item: it is done with once nothing it opened is open any more.
nonisolated struct ClickedItemDone {
    /// A menu that opens another is gone for a moment.
    static let closedFor: Duration = .milliseconds(300)
    /// For a click that opens nothing, such as a switch.
    static let nothingOpened: Duration = .seconds(2)

    private(set) var wasOpen = false
    /// When its menu was first seen closed, on the clock of the caller.
    private(set) var closedSince: Duration?

    /// `hasWindow` is for a window that is no menu. It counts at any time, also after a menu was seen.
    mutating func isDone(isMenuOpen: Bool, hasWindow: Bool, after elapsed: Duration) -> Bool {
        if isMenuOpen || hasWindow {
            wasOpen = true
            closedSince = nil
            return false
        }
        guard wasOpen else { return elapsed >= Self.nothingOpened }
        let since = closedSince ?? elapsed
        closedSince = since
        return elapsed - since >= Self.closedFor
    }

    /// A window that was on screen before the click is not the click's, at any level. `isNew` is nil without a reading from before,
    /// and then only a window above the ordinary ones counts.
    static func isOpened(layer: Int, height: CGFloat, barHeight: CGFloat, isNew: Bool?, tooltipLayer: Int = Int(CGWindowLevelForKey(.helpWindow))) -> Bool {
        isNew != false && isPanel(layer: layer, height: height, barHeight: barHeight, countsOrdinary: isNew == true, tooltipLayer: tooltipLayer)
    }

    /// Taller than the bar leaves out the app's own icons and a tooltip of one line. `countsOrdinary` is for a window known to belong to the click.
    static func isPanel(layer: Int, height: CGFloat, barHeight: CGFloat, countsOrdinary: Bool = false, tooltipLayer: Int = Int(CGWindowLevelForKey(.helpWindow))) -> Bool {
        height > barHeight && layer != tooltipLayer && (layer > 0 || (countsOrdinary && layer == 0))
    }
}
