//
//  PunktoBar.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import SwiftUI
import ThawBar

/// The Punkto Bar under Punkto's item, listing the hidden apps. The panel is made on first use, so
/// the menu bar process stays small for users who leave the setting off.
final class PunktoBar {
    private let host: PunktoBarHost
    private var panel: ThawBarPanel?

    init(host: PunktoBarHost) {
        self.host = host
    }

    /// A bar still closing on screen counts as closed, so a click opens it again.
    var isOpen: Bool {
        panel?.currentSection != nil
    }

    /// Opens the bar under Punkto's item, or closes it when it is open.
    func toggle() {
        if isOpen {
            close()
            return
        }
        let panel = panel ?? makePanel()
        guard let screen = host.anchorIconWindow?.screen ?? NSScreen.main else { return }
        panel.show(section: .hidden, on: screen)
    }

    func close() {
        guard isOpen else { return }
        panel?.hide()
    }

    private func makePanel() -> ThawBarPanel {
        let panel = ThawBarPanel()
        // Created in code, so AppKit would otherwise free it on the first close.
        panel.isReleasedWhenClosed = false
        let spaces = NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
        let screens = NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
        panel.performSetup(host: host, spaceOrDisplayChanges: spaces.merge(with: screens).map { _ in () })
        self.panel = panel
        return panel
    }
}

/// Punkto's answers to the Thaw Bar: Thaw's default look, a fixed arrangement, centered under Punkto's item.
/// The panel holds this strongly, so the item's window is reached through a closure that holds nothing.
final class PunktoBarHost: ThawBarHost {
    private let entries: () -> [PunktoHiddenItem]
    private let opener: PunktoItemOpener
    private let itemWindow: () -> NSWindow?
    private let lookAfterOpening: () async -> Void
    private let badge: (String) -> String?

    init(
        entries: @escaping () -> [PunktoHiddenItem],
        opener: PunktoItemOpener,
        itemWindow: @escaping () -> NSWindow?,
        lookAfterOpening: @escaping () async -> Void = {},
        badge: @escaping (String) -> String? = { _ in nil }
    ) {
        self.entries = entries
        self.opener = opener
        self.itemWindow = itemWindow
        self.lookAfterOpening = lookAfterOpening
        self.badge = badge
    }

    // MARK: Drawing

    func chrome(_ content: some View, shape: ThawBarBorderShape, on _: NSScreen) -> AnyView {
        AnyView(content.modifier(PunktoBarSurface(shape: shape)))
    }

    let outline = ThawBarOutline(cornerRoundness: 0, hasRoundedShape: false, notchInset: 0, border: nil, castsShadow: true)

    func arrangement(on _: CGDirectDisplayID) -> ThawBarArrangement {
        ThawBarArrangement(
            layout: .horizontal,
            gridColumns: 4,
            itemSpacing: ThawBarItemSize.defaultItemSpacing,
            itemScale: ThawBarItemSize.defaultScale,
            trimsItemMargins: false
        )
    }

    /// Thaw's default.
    let tooltipDelay: TimeInterval = 0.5

    // MARK: Placement

    func location(on _: CGDirectDisplayID) -> ThawBarLocation {
        .thawIcon
    }

    let opensAtPointerFromShortcut = false

    /// Without a window, as with the None icon style, the bar opens at the right edge.
    var showsAnchorIcon: Bool {
        anchorIconWindow != nil
    }

    let isPositionLocked = true

    func isPointerInEmptyMenuBarSpace(on _: NSScreen) -> Bool {
        false
    }

    var anchorIcon: ThawBarAnchorIcon? {
        guard let window = anchorIconWindow, window.windowNumber > 0 else { return nil }
        return ThawBarAnchorIcon(windowID: Self.windowID(for: window.windowNumber), cachedBounds: Self.quartzFrame(of: window.frame))
    }

    /// A window number can outgrow `CGWindowID`; then no window matches and the bar uses the frame read here.
    nonisolated static func windowID(for windowNumber: Int) -> CGWindowID {
        CGWindowID(exactly: windowNumber) ?? 0
    }

    var anchorIconWindow: NSWindow? {
        itemWindow()
    }

    func isPointerOnFolderIcon() -> Bool {
        false
    }

    /// Quartz measures down from the top of the primary screen; AppKit up from its bottom.
    static func quartzFrame(of frame: CGRect) -> CGRect {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 0
        return CGRect(x: frame.minX, y: primaryHeight - frame.maxY, width: frame.width, height: frame.height)
    }

    // MARK: Lifecycle

    func makeSource(for _: MenuBarSectionName, folderMembers _: [String]?) -> (any ThawBarSource)? {
        PunktoBarSource(entries: entries(), opener: opener, icon: PunktoHiddenItems.icon(for:), badge: badge)
    }

    func barWillOpen(section _: MenuBarSectionName) {}

    func barPresentedDidChange(_: Bool) {}

    func barWillAppear(_: ThawBarPanel, on _: NSScreen) {}

    func refreshAfterOpening() async {
        await lookAfterOpening()
    }

    /// Nothing was revealed for the bar, so it only has to close before an item opens.
    func hideSection(_: MenuBarSectionName, closing panel: ThawBarPanel?) {
        guard let panel, panel.isVisible else { return }
        panel.close()
    }

    func dismissBar(_ panel: ThawBarPanel, onOutsidePress _: NSEvent) {
        panel.hide()
    }

    func barDidClose(owningSection _: MenuBarSectionName?) {}
}
