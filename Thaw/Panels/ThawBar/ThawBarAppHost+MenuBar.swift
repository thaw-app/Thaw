//
//  ThawBarAppHost+MenuBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// The Thaw Bar inside the menu bar, over the front app's menus.
extension ThawBarAppHost {
    func menuBarSlot(on screen: NSScreen) -> ClosedRange<CGFloat>? {
        menuBarRoom = appState.flatMap { ThawBarMenuBarRoom.live(on: screen, appState: $0) }
        return menuBarRoom?.slot
    }

    func menuBarChrome(_ content: some View, on screen: NSScreen) -> AnyView {
        guard let appState else {
            return AnyView(content.thawTextSize())
        }
        return AnyView(ThawBarMenuBarInk(menuBarManager: appState.menuBarManager, screen: screen) { content }.thawTextSize())
    }

    /// Lifts only this host's cover: a folder bar has a host of its own, and the main bar may still be in the menu bar.
    func barDidLeaveMenuBar() {
        menuBarRoom = nil
        guard coversMenus else { return }
        coversMenus = false
        menuBarCover.hide()
        let panel = appState?.menuBarManager.thawBarPanelIfCreated
        panel?.unregisterAsMenuBarOverlay()
        panel?.level = ThawBarPanel.level(isInMenuBar: false)
        appState?.leadingBar.thawBarLeftMenuBar()
    }

    /// Covers the menus before the bar orders in above them.
    func coverMenus(for panel: ThawBarPanel, on screen: NSScreen) {
        panel.level = ThawBarPanel.level(isInMenuBar: panel.isInMenuBar)
        guard panel.isInMenuBar, let menuBarRoom, let menuBarManager = appState?.menuBarManager else {
            barDidLeaveMenuBar()
            return
        }
        let average = menuBarManager.averageColors[screen.displayID].flatMap { NSColor(cgColor: $0.color) }
        coversMenus = true
        panel.registerAsMenuBarOverlay()
        menuBarCover.show(
            over: menuBarRoom.coveredMenus,
            fallback: average ?? .windowBackgroundColor,
            capture: { [weak menuBarManager] in await menuBarManager?.backdrop.capture($0) },
            onDismiss: { [weak panel] in panel?.hide() }
        )
    }
}

extension ThawBarPanel {
    /// Above CoveredBar's still, which would hide the bar's end and take its clicks.
    static func level(isInMenuBar: Bool) -> NSWindow.Level {
        isInMenuBar ? NSWindow.Level(rawValue: CoveredBarPanel.coverLevel.rawValue + 1) : .mainMenu + 1
    }

    /// A picture of the menu bar leaves these out.
    static var windowsInMenuBar: Set<CGWindowID> {
        let bars = NSApplication.shared.windows.compactMap { $0 as? ThawBarPanel }.filter(\.isInMenuBar)
        return Set(bars.flatMap { [$0, ($0.host as? ThawBarAppHost)?.menuBarCover.panel] }.compactMap { $0?.windowServerID })
    }
}

/// The menu bar's own ink: black over a bright menu bar, white over a dark one.
private struct ThawBarMenuBarInk<Content: View>: View {
    let menuBarManager: MenuBarManager
    let screen: NSScreen
    @ViewBuilder let content: Content

    var body: some View {
        let sample = menuBarManager.averageColors[screen.displayID]
        content.foregroundStyle(sample.map { $0.isBright(for: screen) ? Color.black : .white } ?? .primary)
    }
}
