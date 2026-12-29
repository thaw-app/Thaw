//
//  ThawBarHost.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Accessibility
import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// Corners, border, notch inset, shadow and beam: the parts of the look the bar lays out itself.
public struct ThawBarOutline: Equatable {
    /// The Corners slider, from 0 for square corners to 1 for fully round ends.
    public var cornerRoundness: Double
    /// Adds 2 pt above and below the items on notched screens.
    public var hasRoundedShape: Bool
    /// On notched screens the content is this much shorter at top and bottom; 0 for none.
    public var notchInset: CGFloat
    /// Drawn over the bar along its clip; nil for none.
    public var border: ThawBarStroke?
    /// Whether the panel casts a shadow.
    public var castsShadow: Bool
    /// Light that circles the outline while the bar is open; off for none.
    public var beam: SearchFieldBeam

    public init(cornerRoundness: Double, hasRoundedShape: Bool, notchInset: CGFloat, border: ThawBarStroke?, castsShadow: Bool, beam: SearchFieldBeam = .off) {
        self.cornerRoundness = cornerRoundness
        self.hasRoundedShape = hasRoundedShape
        self.notchInset = notchInset
        self.border = border
        self.castsShadow = castsShadow
        self.beam = beam
    }
}

/// A line drawn along the bar's outline.
public struct ThawBarStroke: Equatable {
    public var width: CGFloat
    public var color: CGColor

    public init(width: CGFloat, color: CGColor) {
        self.width = width
        self.color = color
    }
}

/// How the bar arranges and sizes items on one display.
public struct ThawBarArrangement: Equatable {
    /// The column counts a grid can have.
    public nonisolated static let gridColumnRange: ClosedRange<Int> = 2 ... 10

    public var layout: ThawBarLayout
    /// Clamped to gridColumnRange.
    public var gridColumns: Int {
        didSet { gridColumns = Self.clampedGridColumns(gridColumns) }
    }

    /// Points before scaling, as ThawBarItemSize.itemSpacing(points:) takes them.
    public var itemSpacing: Double
    public var itemScale: Double
    public var trimsItemMargins: Bool
    /// Whether each item has its name under it.
    public var showsItemNames: Bool

    public init(
        layout: ThawBarLayout,
        gridColumns: Int,
        itemSpacing: Double,
        itemScale: Double,
        trimsItemMargins: Bool,
        showsItemNames: Bool = false
    ) {
        self.layout = layout
        self.gridColumns = Self.clampedGridColumns(gridColumns)
        self.itemSpacing = itemSpacing
        self.itemScale = itemScale
        self.trimsItemMargins = trimsItemMargins
        self.showsItemNames = showsItemNames
    }

    public nonisolated static func clampedGridColumns(_ value: Int) -> Int {
        Swift.max(gridColumnRange.lowerBound, Swift.min(value, gridColumnRange.upperBound))
    }
}

/// The host's own menu bar icon, which Thaw icon placement centers the bar under.
public nonisolated struct ThawBarAnchorIcon: Equatable, Sendable {
    public var windowID: CGWindowID
    /// Last known bounds in Quartz global coordinates, used while the window reports none.
    public var cachedBounds: CGRect

    public init(windowID: CGWindowID, cachedBounds: CGRect) {
        self.windowID = windowID
        self.cachedBounds = cachedBounds
    }
}

/// What the Thaw Bar asks of the app that hosts it, beside the items its source supplies.
/// The panel holds its host strongly, so a host must not hold the panel, or the panel's owner, strongly.
///
/// The bar's own text is looked up in the host app's Localizable string catalog, which needs these
/// keys to show it translated: "%@ Bar" (the panel's title, with the app's name), "Loading menu bar
/// items…", "Couldn’t load menu bar items", "Couldn’t show menu bar items", "Click", "Right-click",
/// "Move left" and "Moved %@ left", and the last two for right, up and down.
@MainActor
public protocol ThawBarHost: AnyObject {
    // MARK: Drawing: read while the bar draws, so observable state read here redraws it.

    var outline: ThawBarOutline { get }
    func arrangement(on display: CGDirectDisplayID) -> ThawBarArrangement
    var tooltipDelay: TimeInterval { get }
    /// The backdrop and ink behind and on the bar's content. The bar clips the result to shape.
    /// State the returned view reads in its own body redraws only that view, not the items.
    /// Defaults to a material backdrop with the system's ink.
    func chrome(_ content: some View, shape: ThawBarBorderShape, on screen: NSScreen) -> AnyView

    /// The ink on the bar's items while the bar is inside the menu bar, where it has no backdrop of its own.
    /// Defaults to the system's ink.
    func menuBarChrome(_ content: some View, on screen: NSScreen) -> AnyView

    // MARK: The menu bar the bar hangs from: read while drawing and placing.

    /// Defaults to the height of the screen's menu bar window, looked up on each call.
    func menuBarHeight(on screen: NSScreen) -> CGFloat
    /// Defaults to whether the screen has a notch cut into its top edge.
    func hasNotch(_ screen: NSScreen) -> Bool

    // MARK: Placement: read on open and each time the bar is placed again.

    func location(on display: CGDirectDisplayID) -> ThawBarLocation
    /// The x range, in screen coordinates, the bar may fill inside the screen's menu bar. Read once per open,
    /// for the menu bar location. Nil, the default, opens the bar below the menu bar instead.
    func menuBarSlot(on screen: NSScreen) -> ClosedRange<CGFloat>?
    /// The bar outgrew its slot and moved below the menu bar; it stays open.
    func barDidLeaveMenuBar()
    /// A shortcut opens the bar centered on the pointer instead of at its location.
    var opensAtPointerFromShortcut: Bool { get }
    /// Whether the anchor icon is shown; while it is off, Thaw icon placement uses the right edge.
    var showsAnchorIcon: Bool { get }
    /// Followed with Observations once set up, so it must be observable to follow changes.
    var isPositionLocked: Bool { get }
    /// Decides Dynamic placement: true opens under the pointer, false under the icon.
    func isPointerInEmptyMenuBarSpace(on screen: NSScreen) -> Bool
    /// Nil logs a warning and parks the bar at the right edge, with one retry.
    var anchorIcon: ThawBarAnchorIcon? { get }
    /// The icon as macOS places it now, read once after each open under it, since anchorIcon can be from before the
    /// person moved it. Nil, the default, keeps the bar at anchorIcon.
    func freshAnchorIcon() async -> ThawBarAnchorIcon?
    /// The icon's live window; a click on it, or on the column above it, is not an outside click.
    var anchorIconWindow: NSWindow? { get }
    /// In folder presentation, a click on the folder's icon is not an outside click.
    func isPointerOnFolderIcon() -> Bool

    // MARK: Lifecycle, in the order the bar calls it.

    /// First thing in show(); nil leaves the bar closed.
    func makeSource(for section: MenuBarSectionName, folderMembers: [String]?) -> (any ThawBarSource)?
    /// Before the bar reads its placement.
    func barWillOpen(section: MenuBarSectionName)
    /// True just before the bar takes a section on show; false just after it lets go of it on close.
    func barPresentedDidChange(_ isPresented: Bool)
    /// After sizing and placement, just before the panel orders in.
    func barWillAppear(_ panel: ThawBarPanel, on screen: NSScreen)
    /// Runs in a task the bar cancels on close and on the next open, for section presentation only.
    /// Check Task.isCancelled between steps.
    func refreshAfterOpening() async
    /// The bar is done with a section: an item opens, a link is followed, Esc, or hide().
    /// Hide the section's items, and close panel when the bar should go with them, with close(), or
    /// hide(), which doesn't call back here: an item's click waits up to 200 ms for it to close before
    /// opening the item, and a link's window would open under it. A panel left open stays up after
    /// the item opens. The bar closes itself afterwards only on Esc and hide().
    func hideSection(_ section: MenuBarSectionName, closing panel: ThawBarPanel?)
    /// An outside press closes the bar: note it if needed, then call panel.hide().
    func dismissBar(_ panel: ThawBarPanel, onOutsidePress event: NSEvent)
    /// After the bar let go of its section. Its glass may still be closing on screen, taking no input.
    /// owningSection is the closed section in section presentation, nil for folders.
    func barDidClose(owningSection: MenuBarSectionName?)
    /// Can come often. Defaults to nothing.
    func barWasRead(by technology: AccessibilityTechnology)
}

public extension ThawBarHost {
    func barWasRead(by _: AccessibilityTechnology) {
        // A host without anything over the menu bar has nothing to do.
    }

    func chrome(_ content: some View, shape: ThawBarBorderShape, on _: NSScreen) -> AnyView {
        AnyView(content.background(.regularMaterial, in: shape))
    }

    func menuBarChrome(_ content: some View, on _: NSScreen) -> AnyView {
        AnyView(content)
    }

    func menuBarSlot(on _: NSScreen) -> ClosedRange<CGFloat>? {
        nil
    }

    func freshAnchorIcon() async -> ThawBarAnchorIcon? {
        nil
    }

    func barDidLeaveMenuBar() {
        // A host that offers no slot has nothing to put back.
    }

    /// The live menu bar window's height. Before it is listed, a notched menu bar is as tall as
    /// the notch, and any other the status bar's thickness.
    func menuBarHeight(on screen: NSScreen) -> CGFloat {
        if let height = WindowInfo.menuBarWindow(for: screen.thawBarDisplayID)?.bounds.height, height > 0 {
            return height
        }
        if hasNotch(screen), screen.safeAreaInsets.top > 0 {
            return screen.safeAreaInsets.top
        }
        return NSStatusBar.system.thickness
    }

    func hasNotch(_ screen: NSScreen) -> Bool {
        screen.auxiliaryTopLeftArea != nil
    }
}
