//
//  RevealMotion+Live.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import SwiftUI
import ThawUI

extension RevealMotion {
    /// The motion over the live menu bar. It ends early when a display changes, the Space changes,
    /// the bar's presentation changes, as when it hides for a full-screen app, or Thaw quits.
    static func live(appState: AppState, displayInvalidations: AnyPublisher<Void, Never>) -> RevealMotion {
        let panels = RevealVeilPanels()
        let environment = Environment(
            isAllowed: {
                Defaults.bool(forKey: .enableRevealMotion) && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            },
            layout: { [weak appState] change in
                appState.flatMap { liveLayout(for: change, appState: $0) }
            },
            present: panels.present,
            dismiss: panels.dismiss,
            now: { Date() },
            sleep: { try await Task.sleep(for: $0) }
        )
        let endSignals = Publishers.MergeMany(
            displayInvalidations,
            NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification).map { _ in () }.eraseToAnyPublisher(),
            NSApp.publisher(for: \.currentSystemPresentationOptions).dropFirst().map { _ in () }.eraseToAnyPublisher(),
            NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification).map { _ in () }.eraseToAnyPublisher()
        )
        .receive(on: DispatchQueue.main)
        return RevealMotion(environment: environment, endSignals: endSignals.eraseToAnyPublisher())
    }

    /// The items a change shows or hides, from the item cache, as the Thaw Bar would list them. The leading-edge
    /// watcher's live reading, when it has one, wins over the edge worked out from cached frames.
    private static func liveLayout(for change: RevealMotionPlan.Change, appState: AppState) -> RevealMotionPlan.Layout? {
        let manager = appState.menuBarManager
        guard !manager.isMenuBarHiddenBySystem else {
            diagLog.debug("reveal motion: no veil, the menu bar is hidden by the system")
            return nil
        }
        // Each cached list runs left to right; the plan wants the items nearest the divider first.
        let widths = { (sections: [MenuBarSectionName]) in
            sections.flatMap { name in
                ThawBarItems.items(in: name, itemManager: appState.itemManager, menuBarManager: manager).reversed().map(\.bounds.width)
            }
        }
        let visibleItems = appState.itemInventory.managedItems.filter { item in
            MenuBarLeadingEdgeWatcher.anchorsEdge(
                width: item.bounds.width,
                isVisibleControlItem: item.tag.matchesVisibleControlItem,
                isOnScreen: item.isOnScreen,
                isInVisibleSection: manager.sectionController.section(for: item) == .visible
            )
        }
        let screens = NSScreen.screens
        guard let divider = RevealMotionPlan.divider(
            watched: manager.leadingEdgeWatcher.leadingEdge.map { (x: $0.x, screen: $0.screenFrame) },
            visible: visibleItems.map { (frame: $0.bounds, isTransient: $0.tag.isTransientIndicator) },
            screens: screens.map(\.cgFrame)
        ) else {
            diagLog.debug("reveal motion: no veil, the visible run's edge is unknown (\(visibleItems.count) visible items)")
            return nil
        }
        let bars = screens.filter { $0.isSystemMenuBarVisible() }.map { screen in
            RevealMotionPlan.Bar(
                displayID: screen.displayID,
                frame: screen.cgFrame,
                height: screen.getMenuBarHeight() ?? screen.menuBarHeightFallback,
                notchMaxX: screen.frameOfNotch?.maxX
            )
        }
        let layout = RevealMotionPlan.layout(
            widths: widths(change.sections),
            keptWidths: widths(change.kept),
            dividerX: divider.x,
            dividerScreen: divider.screen,
            bars: bars
        )
        diagLog.debug("reveal motion: \(change.direction) \(change.sections), widths=\(widths(change.sections)), kept=\(widths(change.kept)), divider=\(divider.x), bars=\(bars.count), bands=\(layout?.bands.map(\.rect) ?? [])")
        return layout
    }

    private static let diagLog = DiagLog(category: "RevealMotion")
}

/// One veil panel per display, above the bar's items and passing every click through to them.
@MainActor
private final class RevealVeilPanels {
    private var panels: [CGDirectDisplayID: (panel: NSPanel, host: NSHostingView<RevealVeilView>)] = [:]

    func present(_ layout: RevealMotionPlan.Layout, _ motion: RevealMotionPlan.Motion, _ start: Date) {
        let shown = Set(layout.bands.map(\.displayID))
        for (displayID, entry) in panels where !shown.contains(displayID) {
            remove(entry.panel)
            panels[displayID] = nil
        }
        for band in layout.bands {
            guard let frame = NSScreen.cocoaRect(fromCG: band.rect) else { continue }
            let view = RevealVeilView(slots: layout.slots, motion: motion, start: start)
            // In the system's light mode the glass would flash white over a menu bar that is dark.
            let appearance = MenuBarPanelWindow.appearance(menuBarIsDark: Bridging.isMenuBarDark(on: band.displayID))
            if let entry = panels[band.displayID] {
                entry.host.rootView = view
                entry.panel.appearance = appearance
                entry.panel.setFrame(frame, display: false)
                continue
            }
            let host = NSHostingView(rootView: view)
            // The panel's frame is the band's; the view must not resize it to fit.
            host.sizingOptions = []
            let panel = NSPanel.menuBarOverlay(opaque: false, absorbsClicks: false)
            panel.appearance = appearance
            panel.contentView = host
            panel.setFrame(frame, display: false)
            panel.orderFrontRegardless()
            // Unregistered, it reads as an open menu, and hiding waits for it to close.
            panel.registerAsMenuBarOverlay()
            panels[band.displayID] = (panel, host)
        }
    }

    func dismiss() {
        for entry in panels.values {
            remove(entry.panel)
        }
        panels.removeAll()
    }

    private func remove(_ panel: NSPanel) {
        panel.unregisterAsMenuBarOverlay()
        panel.orderOut(nil)
    }
}

/// A frosted capsule over the band, each slot's part faded to its level.
private struct RevealVeilView: View {
    let slots: [ClosedRange<CGFloat>]
    let motion: RevealMotionPlan.Motion
    let start: Date

    var body: some View {
        TimelineView(.animation) { context in
            let levels = motion.levels(at: context.date.timeIntervalSince(start))
            GeometryReader { proxy in
                let stops = RevealMotionPlan.maskStops(levels: levels, slots: slots, bandWidth: proxy.size.width)
                Color.clear
                    .thawGlass(.borderlessPanel, in: Capsule())
                    .mask {
                        LinearGradient(
                            stops: stops.map { Gradient.Stop(color: .black.opacity($0.opacity), location: $0.location) },
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    }
            }
        }
        .accessibilityHidden(true)
    }
}
