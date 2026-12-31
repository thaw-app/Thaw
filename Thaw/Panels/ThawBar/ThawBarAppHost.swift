//
//  ThawBarAppHost.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Accessibility
import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// Thaw's answers to the Thaw Bar, read from AppState. The panel owns this, and this holds AppState
/// weakly, so AppState, MenuBarManager, the panel and this form no cycle.
@MainActor
final class ThawBarAppHost: ThawBarHost {
    weak var appState: AppState?

    /// Samples the backdrop behind the bar for the chrome.
    let colorManager = ThawBarColorManager()

    /// The bar tells the host that it opened before it takes the section itself.
    private var contents = CoveredBar.Contents()
    let menuBarCover = ThawBarMenuBarCover()
    /// The room found for the open under way, or the one the bar is in.
    var menuBarRoom: ThawBarMenuBarRoom?
    /// Whether this host's bar covers the menus, which outlives a later open that finds no room.
    var coversMenus = false

    /// Spans an open from barWillOpen to the first frame after the panel orders in.
    private var opening: ResponseSignposts.Mark?

    init(appState: AppState?) {
        self.appState = appState
    }

    // MARK: Drawing

    var outline: ThawBarOutline {
        guard let appState else {
            return ThawBarOutline(cornerRoundness: 0, hasRoundedShape: false, notchInset: 0, border: nil, castsShadow: true)
        }
        let configuration = appState.appearanceManager.configuration
        let appearance = configuration.resolvedThawBarAppearance
        return ThawBarOutline(
            cornerRoundness: appearance.cornerRoundness,
            hasRoundedShape: appearance.hasRoundedShape,
            notchInset: configuration.shapeKind != .noShape && configuration.isInset ? appState.appearanceManager.menuBarInsetAmount : 0,
            border: appearance.hasBorder ? ThawBarStroke(width: CGFloat(appearance.borderWidth), color: appearance.borderColor) : nil,
            castsShadow: appearance.hasShadow || appearance.backgroundHasShadow,
            beam: appearance.beam
        )
    }

    func arrangement(on display: CGDirectDisplayID) -> ThawBarArrangement {
        let configuration = appState?.settings.displaySettings.configuration(for: display) ?? .defaultConfiguration
        return ThawBarArrangement(
            layout: configuration.thawBarLayout,
            gridColumns: configuration.gridColumns,
            itemSpacing: configuration.thawBarItemSpacing,
            itemScale: configuration.thawBarItemScale,
            trimsItemMargins: configuration.thawBarTrimsItemMargins,
            showsItemNames: configuration.thawBarShowsItemNames
        )
    }

    var tooltipDelay: TimeInterval {
        appState?.settings.visibility.tooltipDelay ?? Defaults.DefaultValue.tooltipDelay
    }

    /// The bar's own words, such as Loading, follow the app's text size from here: the package draws the bar
    /// for apps that have no text size setting.
    func chrome(_ content: some View, shape: ThawBarBorderShape, on screen: NSScreen) -> AnyView {
        guard let appState else {
            return AnyView(content.thawTextSize())
        }
        let configuration = appState.appearanceManager.configuration
        return AnyView(ThawBarChrome(
            colorManager: colorManager,
            menuBarManager: appState.menuBarManager,
            screen: screen,
            appearance: configuration.resolvedThawBarAppearance,
            overridesMenuBar: configuration.thawBarAppearance.overridesMenuBar,
            shape: shape
        ) {
            content
        }
        .thawTextSize())
    }

    // MARK: The menu bar

    func menuBarHeight(on screen: NSScreen) -> CGFloat {
        screen.getMenuBarHeightEstimate()
    }

    /// Honors the debug setting that simulates a notch.
    func hasNotch(_ screen: NSScreen) -> Bool {
        screen.hasNotch
    }

    // MARK: Placement

    func location(on display: CGDirectDisplayID) -> ThawBarLocation {
        appState?.settings.displaySettings.thawBarLocation(for: display) ?? .dynamic
    }

    var opensAtPointerFromShortcut: Bool {
        appState?.settings.thawBar.thawBarLocationOnHotkey ?? false
    }

    var showsAnchorIcon: Bool {
        appState?.settings.general.showThawIcon ?? false
    }

    /// Settings are observable, so the bar's Observations follows the switch.
    var isPositionLocked: Bool {
        appState?.settings.thawBar.lockThawBarPosition ?? false
    }

    func isPointerInEmptyMenuBarSpace(on screen: NSScreen) -> Bool {
        guard let appState else {
            return false
        }
        return appState.hidEventManager.isMouseInsideEmptyMenuBarSpace(appState: appState, screen: screen)
    }

    /// The Thaw icon, as the item cache last saw it.
    var anchorIcon: ThawBarAnchorIcon? {
        appState?.itemManager.coveredBar?.anchorIcon ?? appState?.itemInventory.managedItems.first(matching: .visibleControlItem).map {
            ThawBarAnchorIcon(windowID: $0.windowID, cachedBounds: $0.bounds)
        }
    }

    /// Reads only Thaw's own items, which takes milliseconds. While the bar is covered, the icon's place beneath
    /// the cover is the one to use.
    func freshAnchorIcon() async -> ThawBarAnchorIcon? {
        guard let itemManager = appState?.itemManager, itemManager.coveredBar?.hasPlacesBeneathCover != true,
              let icon = itemManager.managedItems.first(matching: .visibleControlItem),
              let fresh = await ClickBoundsRead.ownApp(of: icon)?.first(matching: .visibleControlItem),
              // The bar can be covered during the read.
              itemManager.coveredBar?.hasPlacesBeneathCover != true
        else { return nil }
        return ThawBarAnchorIcon(windowID: fresh.windowID, cachedBounds: fresh.bounds)
    }

    var anchorIconWindow: NSWindow? {
        appState?.menuBarManager.section(withName: .visible)?.controlItem.window
    }

    func isPointerOnFolderIcon() -> Bool {
        appState?.groupFolders.iconContainsPointer() == true
    }

    // MARK: Lifecycle

    func makeSource(for section: MenuBarSectionName, folderMembers: [String]?) -> (any ThawBarSource)? {
        guard let appState else {
            return nil
        }
        contents = .init(section: folderMembers == nil ? section : nil, folder: folderMembers)
        return ThawBarItemSource(appState: appState, section: section, folderMembers: folderMembers, foldsKeptFolders: folderMembers == nil)
    }

    func barWillOpen(section _: MenuBarSectionName) {
        opening = ResponseSignposts.begin(.thawBarOpen)
        guard let appState else { return }
        appState.menuBarManager.nativeAppHidingExperiment.refreshUserSwitchedOffApps(among: appState.itemInventory.managedItems)
    }

    /// The item image cache reads the bar's section while this is set, so the bar sets it first and clears it last.
    func barPresentedDidChange(_ isPresented: Bool) {
        appState?.navigationState.isThawBarPresented = isPresented
        guard let appState else { return }
        appState.itemManager.thawBarPresentationDidChange(isPresented ? contents : nil, appState: appState)
    }

    func barWasRead(by technology: AccessibilityTechnology) {
        appState?.itemManager.coveredBar?.readers.noteRead(by: technology)
    }

    /// Updates the color before the panel shows; queued frame-change updates would flash the wrong color.
    func barWillAppear(_ panel: ThawBarPanel, on screen: NSScreen) {
        coverMenus(for: panel, on: screen)
        colorManager.updateAllProperties(with: panel.frame, screen: screen)
        if let opening {
            ResponseSignposts.endAtNextFrame(opening)
        }
        opening = nil
    }

    func refreshAfterOpening() async {
        guard let appState else { return }
        guard !Task.isCancelled else { return }
        // Wait for control windows after screen activation; stale bounds can classify everything Visible and empty Hidden.
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        await appState.itemManager.cacheItemsIfNeeded()
        guard !Task.isCancelled else { return }
        await appState.imageCache.recaptureIfWarranted()
    }

    /// Hiding a revealed section closes the bar too, so the panel isn't closed here.
    func hideSection(_ section: MenuBarSectionName, closing _: ThawBarPanel?) {
        appState?.menuBarManager.section(withName: section)?.hide()
    }

    func dismissBar(_ panel: ThawBarPanel, onOutsidePress event: NSEvent) {
        panel.hide(dismissedBy: MousePress(event))
    }

    func barDidClose(owningSection: MenuBarSectionName?) {
        barDidLeaveMenuBar()
        if let owningSection {
            resetSectionState(after: owningSection)
        } else {
            appState?.groupFolders.openFolder = nil
            appState?.itemManager.coveredBar?.hangingFolderDidChange(nil)
        }
        appState?.restoreAccessoryPolicyIfUnused()
        MemoryReclaimer.scheduleRelief(reason: "Thaw Bar closed")
    }

    /// Stops the closed section's countdown too, or it outlives the bar and hides a section revealed inline later.
    private func resetSectionState(after closingSection: MenuBarSectionName) {
        guard let menuBarManager = appState?.menuBarManager else { return }
        menuBarManager.rehideController?.hidden(closingSection, closingPresentation: false)
        menuBarManager.showOnHoverAllowed = true
        for section in menuBarManager.sections {
            section.desiredState = .hideSection
            section.updateControlItemState(for: nil)
        }
    }
}
