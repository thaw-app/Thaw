//
//  MenuPositionRepair.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine

/// Works around a macOS bug that opens apps' menus away from their icons.
///
/// After a display turns off and on, macOS can draw the menu bar items in the
/// right place without telling the apps, which then open their menus at the old
/// position. An app learns the right one when its item moves. So a helper item
/// is shown at the far right for a moment: every item slides over and back.
@MainActor
final class MenuPositionRepair {
    private static let diagLog = DiagLog(category: "MenuPositionRepair")

    static nonisolated let helperAutosaveName = "Thaw.MenuPositionHelper"

    /// Display changes come in bursts.
    private static let quietPeriod: RunLoop.SchedulerTimeType.Stride = .seconds(2)
    private static let busyDelay: Duration = .seconds(2)
    private static let maximumChecks = 60
    /// Shortly after the change, apps may not take the new position yet.
    private static let repairDelays: [Duration] = [.zero, .seconds(5), .seconds(15), .seconds(30)]

    private weak var appState: AppState?
    private var cancellable: AnyCancellable?
    private var repairTask: Task<Void, Never>?
    private var helper: NSStatusItem?

    func performSetup(with appState: AppState) {
        guard #available(macOS 26.0, *) else {
            return
        }
        self.appState = appState
        cancellable = NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .debounce(for: Self.quietPeriod, scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                repairTask?.cancel()
                repairTask = Task { [weak self] in
                    await self?.repairIfNeeded()
                }
            }
    }

    /// Control Center can keep the item of a process that is gone.
    func stop() {
        cancellable = nil
        repairTask?.cancel()
        removeHelper()
    }

    /// Whether an item's own idea of its left edge is too far from where the
    /// window server draws it. The two differ by a point or two normally.
    static nonisolated func isOff(reportedMinX: CGFloat, drawnMinX: CGFloat) -> Bool {
        abs(reportedMinX - drawnMinX) > 4
    }

    /// Thaw's own icon gets a wrong position together with the other apps'
    /// items. Returns nil if it can't be read.
    private func isThawIconOff() -> Bool? {
        // Control Center owns the window that is drawn, so its ID comes from the
        // item cache; the app's own window doesn't have it.
        let reported = appState?.menuBarManager.controlItem(withName: .visible)?.window?.frame.minX
        let drawn = appState?.itemManager.itemCache.managedItems
            .first(matching: .visibleControlItem)
            .flatMap { Bridging.getWindowBounds(for: $0.windowID)?.minX }
        guard let reported, let drawn else {
            Self.diagLog.warning(
                "Can't compare the \(Constants.displayName) icon's positions: reported \(reported.map { "\($0)" } ?? "none"), drawn \(drawn.map { "\($0)" } ?? "none")"
            )
            return nil
        }
        let isOff = Self.isOff(reportedMinX: reported, drawnMinX: drawn)
        Self.diagLog.info("\(Constants.displayName) icon: reported x=\(reported), drawn x=\(drawn), off=\(isOff)")
        return isOff
    }

    private func repairIfNeeded() async {
        var repairs = 0
        var delays = Self.repairDelays[...]
        for _ in 0 ..< Self.maximumChecks where !Task.isCancelled {
            if await !isBusy() {
                let isOff = isThawIconOff()
                if isOff == false || (isOff == nil && repairs > 0) {
                    return
                }
                guard repairs < Self.repairDelays.count else {
                    Self.diagLog.warning("Menus may still open in the wrong place after \(repairs) repairs")
                    return
                }
                // Waits once before each repair, then checks again.
                if delays.count == Self.repairDelays.count - repairs, let delay = delays.popFirst(), delay > .zero {
                    try? await Task.sleep(for: delay)
                    continue
                }
                if await slideItems() {
                    repairs += 1
                    continue
                }
            }
            try? await Task.sleep(for: Self.busyDelay)
        }
    }

    /// Whether the slide would get in the way of the user or of Thaw's own work.
    private func isBusy() async -> Bool {
        guard let appState else {
            return true
        }
        let itemManager = appState.itemManager
        let isBusy = appState.isDraggingMenuBarItem
            || appState.activeSpace.isFullscreen
            || itemManager.isInStartupSettling
            || itemManager.isResettingLayout
            || itemManager.isRestoringItemOrder
            || itemManager.isApplyingProfileLayout
            || itemManager.isBulkApplyInProgress
            || !itemManager.temporarilyShownItemContexts.isEmpty
            || NSEvent.pressedMouseButtons != 0
        if isBusy {
            return true
        }
        return await itemManager.isAnyMenuBarItemMenuOpen()
    }

    /// Shows the helper while no item can be moved or cached, then caches once,
    /// since passes requested meanwhile are dropped. Returns false if Thaw was busy.
    private func slideItems() async -> Bool {
        guard let itemManager = appState?.itemManager else {
            return false
        }
        var didSlide = false
        try? await MenuBarItemManager.performWithMoveGate(timeout: .seconds(1)) {
            guard await itemManager.cacheGate.begin() else {
                return
            }
            // The leftmost visible item: everything the helper pushes moves with it.
            let probeID = itemManager.itemCache.managedItems(for: .visible).first?.windowID
            let startX = probeID.flatMap { Bridging.getWindowBounds(for: $0)?.minX }
            addHelper()
            var shift: CGFloat = 0
            for _ in 0 ..< 20 where shift == 0 && !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                if let startX, let x = probeID.flatMap({ Bridging.getWindowBounds(for: $0)?.minX }) {
                    shift = x - startX
                }
            }
            try? await Task.sleep(for: .milliseconds(400))
            Self.diagLog.info("Slid the menu bar items to correct where apps open their menus, moved=\(shift != 0)")
            removeHelper()
            // The items take about 0.6 s to slide back.
            try? await Task.sleep(for: .seconds(1))
            await itemManager.cacheGate.end()
            didSlide = true
        }
        if didSlide {
            // Its own task, so that another display change doesn't cancel it.
            Task {
                await itemManager.refreshCacheUntilCycleCompletes(
                    options: .init(skipRecentMoveCheck: true, skipSavedLayoutApply: true)
                )
            }
        }
        return didSlide
    }

    private func addHelper() {
        let name = Self.helperAutosaveName
        // Position 0 is the far right, next to Control Center.
        ControlItemDefaults[.preferredPosition, name] = 0
        ControlItemDefaults[.visible, name] = true
        ControlItemDefaults[.visibleCC, name] = true
        let item = NSStatusBar.system.statusItem(withLength: 1)
        item.autosaveName = name
        item.button?.alphaValue = 0
        helper = item
    }

    private func removeHelper() {
        guard let helper else {
            return
        }
        self.helper = nil
        NSStatusBar.system.removeStatusItem(helper)
        let name = Self.helperAutosaveName
        ControlItemDefaults[.preferredPosition, name] = nil
        ControlItemDefaults[.visible, name] = nil
        ControlItemDefaults[.visibleCC, name] = nil
    }
}
