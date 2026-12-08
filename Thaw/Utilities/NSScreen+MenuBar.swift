//
//  NSScreen+MenuBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import os.lock
import SwiftUI
import ThawAXCore
import ThawAXProvider

extension NSScreen {
    private static nonisolated let diagLog = DiagLog(category: "NSScreen")

    /// The screen the pointer is currently over.
    static var screenWithMouse: NSScreen? {
        screens.first { $0.frame.contains(NSEvent.mouseLocation) }
    }

    /// The screen whose menu bar is currently the active one.
    static var screenWithActiveMenuBar: NSScreen? {
        guard let activeDisplayID = Bridging.getActiveMenuBarDisplayID() else {
            return nil
        }
        return screen(for: activeDisplayID)
    }

    /// The screen whose menu bar is active, else the main screen: where hover, scroll and tooltips act,
    /// so nothing reveals on an inactive bar where clicks would do nothing.
    static var activeMenuBarScreenOrMain: NSScreen? {
        screenWithActiveMenuBar ?? main
    }

    /// The screen the pointer is over, else the main screen: where a click or a panel opened by one lands.
    static var screenWithMouseOrMain: NSScreen? {
        screenWithMouse ?? main
    }

    /// The connected screen for a display, or nil when it is not connected.
    static func screen(for displayID: CGDirectDisplayID) -> NSScreen? {
        screens.first { $0.displayID == displayID }
    }

    /// The screen whose display contains point, in Core Graphics global
    /// coordinates (top-left origin).
    static func screen(containingCGPoint point: CGPoint) -> NSScreen? {
        screens.first { CGDisplayBounds($0.displayID).contains(point) }
    }

    /// Every connected display's bounds, in Core Graphics global coordinates.
    static var allDisplayBoundsCG: [CGRect] {
        screens.map { CGDisplayBounds($0.displayID) }
    }

    /// The connected screens that Thaw manages per-display state for (its
    /// Displays settings, overlay panels, average-color capture, screen-count
    /// logic).
    static var managedScreens: [NSScreen] {
        screens
    }

    /// A screen held across a topology change must not schedule retries for
    /// a display that will never grow a menu bar window again.
    static nonisolated func isDisplayActive(_ displayID: CGDirectDisplayID) -> Bool {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &ids, &count) == .success else {
            // Enumeration failed: assume the display is there, or a legitimate
            // retry would be suppressed.
            return true
        }
        return (0 ..< Int(count)).contains { ids[$0] == displayID }
    }

    var displayID: CGDirectDisplayID {
        // A guard rather than a force cast, so a broken AppKit contract names itself.
        guard let displayID = deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID else {
            preconditionFailure("NSScreenNumber missing or not a display ID")
        }
        return displayID
    }

    /// Whether this screen has a notch cut into its menu bar.
    var hasNotch: Bool {
        guard !Defaults.store.bool(forKey: Defaults.Key.debugSimulateNotch.rawValue) else {
            return true
        }
        return auxiliaryTopLeftArea != nil
    }

    /// The rectangle the screen's notch occupies, or nil when it has none.
    var frameOfNotch: CGRect? {
        guard let leftOfNotch = auxiliaryTopLeftArea, let rightOfNotch = auxiliaryTopRightArea else {
            guard Defaults.store.bool(forKey: Defaults.Key.debugSimulateNotch.rawValue) else {
                return nil
            }
            let notchWidth: CGFloat = 120
            let notchHeight = safeAreaInsets.top > 0 ? safeAreaInsets.top : NSStatusBar.system.thickness
            return CGRect(
                x: frame.midX - (notchWidth / 2),
                y: frame.maxY - notchHeight,
                width: notchWidth,
                height: notchHeight
            )
        }
        return CGRect(
            x: leftOfNotch.maxX,
            y: frame.maxY - safeAreaInsets.top,
            width: rightOfNotch.minX - leftOfNotch.maxX,
            height: safeAreaInsets.top
        )
    }

    private static nonisolated let displayCache = OSAllocatedUnfairLock(initialState: MenuBarDisplayCache())

    private static func invalidateApplicationMenuFrameCacheIfNeeded() {
        let currentPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        displayCache.withLock { $0.applicationDidChange(to: currentPID) }
    }

    /// The tallest live menu bar height cached for any display, readable off the
    /// main actor. Nil until getMenuBarHeight() has read one.
    static nonisolated var tallestCachedMenuBarHeight: CGFloat? {
        displayCache.withLock { $0.menuBarHeights.values.max() }
    }

    static func invalidateMenuBarGeometryCache() {
        displayCache.withLock { $0.geometryDidChange() }
    }

    /// Reconnected displays get new IDs, so stale entries would pile up.
    static func cleanupDisconnectedDisplayCaches() {
        let connectedDisplayIDs = Set(NSScreen.managedScreens.map(\.displayID))
        displayCache.withLock { $0.removeDisconnectedDisplays(keeping: connectedDisplayIDs) }
        pendingRetryDisplays.withLock { $0 = $0.filter { connectedDisplayIDs.contains($0) } }
    }

    private static nonisolated let pendingRetryDisplays = OSAllocatedUnfairLock(initialState: Set<CGDirectDisplayID>())
    private static nonisolated let displaysWarnedMissingBar = OSAllocatedUnfairLock(initialState: Set<CGDirectDisplayID>())

    /// Whether a missing bar on this display is news. A display with no bar
    /// is asked about many times a minute; it warns once until its bar is found.
    static nonisolated func shouldWarnMissingMenuBar(on displayID: CGDirectDisplayID) -> Bool {
        displaysWarnedMissingBar.withLock { $0.insert(displayID).inserted }
    }

    static nonisolated func noteMenuBarFound(on displayID: CGDirectDisplayID) {
        _ = displaysWarnedMissingBar.withLock { $0.remove(displayID) }
    }

    /// One pending retry per display, for when the Menubar window is not yet
    /// listed, such as at startup.
    private static func scheduleMenuBarHeightRetry(for displayID: CGDirectDisplayID) {
        // A disconnected display never grows a menu bar window.
        guard isDisplayActive(displayID) else { return }
        let shouldSchedule = pendingRetryDisplays.withLock { $0.insert(displayID).inserted }
        guard shouldSchedule else { return }
        let generation = displayCache.withLock { $0.generation }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + .milliseconds(500)) {
            defer { _ = pendingRetryDisplays.withLock { $0.remove(displayID) } }
            if let menuBarWindow = WindowInfo.menuBarWindow(for: displayID) {
                let height = menuBarWindow.bounds.height
                if height > 0 {
                    guard NSScreen.displayCache.withLock({
                        $0.storeHeight(height, for: displayID, generation: generation)
                    }) else { return }
                    noteMenuBarFound(on: displayID)
                    NSScreen.diagLog.debug("getMenuBarHeight: retry succeeded for display=\(displayID) height=\(Double(height))")
                }
            }
        }
    }

    /// Cached per display. With no Menubar window yet, returns nil and
    /// schedules a retry rather than caching a sentinel.
    func getMenuBarHeight() -> CGFloat? {
        let id = displayID
        if let cached = NSScreen.displayCache.withLock({ $0.menuBarHeights[id] }), cached > 0 {
            return cached
        }
        // A display that is gone gets no warning or retry; those are for startup.
        guard NSScreen.isDisplayActive(id) else {
            return nil
        }
        let generation = NSScreen.displayCache.withLock { $0.generation }
        guard let menuBarWindow = WindowInfo.menuBarWindow(for: id) else {
            if Self.shouldWarnMissingMenuBar(on: id) {
                Self.diagLog.warning("getMenuBarHeight: display=\(id) no menu bar window found, scheduling retry")
            } else {
                Self.diagLog.debug("getMenuBarHeight: display=\(id) still has no menu bar window")
            }
            NSScreen.scheduleMenuBarHeightRetry(for: id)
            return nil
        }
        let height = menuBarWindow.bounds.height
        guard height > 0 else {
            Self.diagLog.warning("getMenuBarHeight: display=\(id) menu bar window has zero height, scheduling retry")
            NSScreen.scheduleMenuBarHeightRetry(for: id)
            return nil
        }
        NSScreen.displayCache.withLock { $0.storeHeight(height, for: id, generation: generation) }
        Self.noteMenuBarFound(on: id)
        Self.diagLog.debug("getMenuBarHeight: display=\(id) liveHeight=\(Double(height)) windowID=\(menuBarWindow.windowID)")
        return height
    }

    /// The live height, else the cached one, else a notch-aware estimate.
    func getMenuBarHeightEstimate() -> CGFloat {
        if let live = getMenuBarHeight() {
            Self.diagLog.debug("getMenuBarHeightEstimate: display=\(displayID) live=\(Double(live))")
            return live
        }
        let id = displayID
        if let cached = NSScreen.displayCache.withLock({ $0.menuBarHeights[id] }), cached > 0 {
            Self.diagLog.debug("getMenuBarHeightEstimate: display=\(id) cacheHit=\(Double(cached))")
            return cached
        }
        let fallback = menuBarHeightFallback
        Self.diagLog.notice("getMenuBarHeightEstimate: display=\(displayID) FALLBACK hasNotch=\(hasNotch) fallback=\(Double(fallback))")
        return fallback
    }

    /// The height to assume before the bar can be measured: a notched bar is as tall as the
    /// notch, any other the status bar's thickness.
    var menuBarHeightFallback: CGFloat {
        Self.menuBarHeightFallback(notchHeight: hasNotch ? safeAreaInsets.top : nil)
    }

    static func menuBarHeightFallback(notchHeight: CGFloat?, thickness: CGFloat = NSStatusBar.system.thickness) -> CGFloat {
        guard let notchHeight, notchHeight > 0 else { return thickness }
        return notchHeight
    }

    /// False while the bar is auto-hidden behind a fullscreen app.
    func isSystemMenuBarVisible() -> Bool {
        // macOS 27 has no status-item windows, so an .itemsOnly list is always
        // empty. The bar window's on-screen state still tracks fullscreen auto-hide.
        let barFrames = Bridging.getMenuBarWindowList(option: [.onScreen]).map(Bridging.getWindowBounds(for:))
        return Self.hasMenuBar(among: barFrames, on: CGDisplayBounds(displayID))
    }

    /// Each display has its own bar window, and a fullscreen app hides only
    /// its own display's. A bar that won't report its frame counts as here.
    static nonisolated func hasMenuBar(among onScreenBarFrames: [CGRect?], on displayBounds: CGRect) -> Bool {
        onScreenBarFrames.contains { frame in
            frame.map { displayBounds.contains(CGPoint(x: $0.midX, y: $0.midY)) } ?? true
        }
    }

    /// The application menu frame from AX, not notch-capped. Cached per display
    /// until the frontmost app or display geometry changes.
    ///
    /// - Parameters:
    ///   - bypassCache: Always query AX; use when polling for changes.
    ///   - matchingOwner: Require the supplied owner and bypass the cache, which does not record AX provenance.
    func getApplicationMenuFrame(bypassCache: Bool = false, matchingOwner owner: pid_t? = nil) -> CGRect? {
        if let owner { return computeApplicationMenuFrame(bypassCache: true, matchingOwner: owner) }
        NSScreen.invalidateApplicationMenuFrameCacheIfNeeded()
        let id = displayID
        if !bypassCache, let cached = NSScreen.displayCache.withLock({ $0.menuFrames[id] }) {
            return cached
        }

        let generation = NSScreen.displayCache.withLock { $0.generation }
        let result = computeApplicationMenuFrame(bypassCache: bypassCache)
        if !bypassCache, let result {
            NSScreen.displayCache.withLock { $0.storeMenuFrame(result, for: id, generation: generation) }
        }
        return result
    }

    private func computeApplicationMenuFrame(bypassCache: Bool, matchingOwner owner: pid_t? = nil) -> CGRect? {
        // Treat the degenerate no-main-screen case like the main screen.
        let isMainScreen = NSScreen.main.map { self == $0 } ?? true

        if let menuFrame = axApplicationMenuFrame(allowOwnerFallback: isMainScreen, matchingOwner: owner) {
            // AX may report display-local coordinates; anchor to this screen's
            // global origin to match status-item bounds.
            return CGRect(x: frame.minX, y: menuFrame.minY, width: menuFrame.width, height: menuFrame.height)
        }

        // AX often reports nothing for secondary screens; borrow the main
        // screen's menu width.
        guard !isMainScreen, let mainFrame = NSScreen.main?.getApplicationMenuFrame(bypassCache: bypassCache, matchingOwner: owner) else {
            return nil
        }
        return CGRect(x: frame.minX, y: mainFrame.minY, width: mainFrame.width, height: mainFrame.height)
    }

    /// The frame union of the menu bar's app-menu children on this screen,
    /// found through an AX hit test at the display origin.
    ///
    /// - Parameter allowOwnerFallback: Whether a failed hit test may fall back
    ///   to the menu bar owner's AX tree, which only describes the main display.
    private func axApplicationMenuFrame(allowOwnerFallback: Bool, matchingOwner owner: pid_t?) -> CGRect? {
        var menuBar = AXHelpers.element(at: CGDisplayBounds(displayID).origin).flatMap { element -> AXElement? in
            guard AXHelpers.roleString(for: element) == kAXMenuBarRole,
                  owner.map({ AXHelpers.pid(for: element) == $0 }) ?? true
            else { return nil }
            return element
        }
        if menuBar == nil, allowOwnerFallback,
           let app = NSWorkspace.shared.menuBarOwningApplication,
           owner.map({ $0 == app.processIdentifier }) ?? true
        {
            menuBar = AXHelpers.application(for: app).flatMap(AXHelpers.menuBar(for:))
        }
        guard let menuBar else {
            return nil
        }

        let menuFrame = AXHelpers.applicationMenuChildFrameUnion(for: menuBar)
        guard !menuFrame.isNull, menuFrame.width > 0 else {
            return nil
        }
        return menuFrame
    }
}
