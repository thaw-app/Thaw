//
//  MenuBarWindowContact.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Decides which displays have a window up against their menu bar. All frames are in Core Graphics screen coordinates.
nonisolated enum MenuBarWindowContact {
    /// One display and how tall its menu bar is.
    struct Bar: Equatable, Sendable {
        let displayID: CGDirectDisplayID
        let displayFrame: CGRect
        let height: CGFloat

        /// The frame's top edge is at the bar or above it, with some of the window below the bar. The placeholder
        /// windows macOS keeps for every app's own menu bar are only as tall as the bar, so they don't reach it.
        func isReached(by frame: CGRect) -> Bool {
            let reach = displayFrame.minY + height + MenuBarWindowContact.tolerance
            let width = min(frame.maxX, displayFrame.maxX) - max(frame.minX, displayFrame.minX)
            return width > MenuBarWindowContact.tolerance && frame.minY <= reach && frame.maxY > reach
        }
    }

    /// How far below the bar a window may start and still touch it.
    static let tolerance: CGFloat = 4

    /// An app's ordinary window that a person can see. The desktop, menus, panels that float and Thaw's overlays
    /// sit at other levels.
    static func isOrdinary(_ window: WindowInfo, ownPID: pid_t) -> Bool {
        window.isOnScreen
            && window.layer == Int(CGWindowLevelForKey(.normalWindow))
            && window.ownerPID != ownPID
            && window.alpha ?? 1 > 0.05
    }

    /// Whether a window touches the menu bar, for each display in bars.
    /// - Parameters:
    ///   - displaysHaveSeparateSpaces: macOS then draws a window only on the display that holds most of it.
    ///   - isAppWithWindows: Whether a process is an app with a Dock icon. Border and overlay tools, which put
    ///     see-through windows at the ordinary level, aren't. Asked last, as it is the slowest check.
    static func touches(
        windows: [WindowInfo],
        bars: [Bar],
        ownPID: pid_t,
        displaysHaveSeparateSpaces: Bool,
        isAppWithWindows: (pid_t) -> Bool
    ) -> [CGDirectDisplayID: Bool] {
        let ordinary = windows.filter { isOrdinary($0, ownPID: ownPID) }
        let touches = bars.map { bar in
            let isTouched = ordinary.contains { window in
                bar.isReached(by: window.bounds)
                    && (!displaysHaveSeparateSpaces || home(of: window.bounds, among: bars) == bar.displayID)
                    && isAppWithWindows(window.ownerPID)
            }
            return (bar.displayID, isTouched)
        }
        return Dictionary(touches) { first, _ in first }
    }

    private static func home(of frame: CGRect, among bars: [Bar]) -> CGDirectDisplayID? {
        func share(_ bar: Bar) -> CGFloat {
            let shared = bar.displayFrame.intersection(frame)
            return shared.width * shared.height
        }
        return bars.max { share($0) < share($1) }?.displayID
    }
}

/// How much of the look a display's menu bar shows. A look that only shades behind the icons would be a third case.
nonisolated enum MenuBarLookVisibility: Equatable {
    case full
    case clear

    /// Clear only when a window is known not to touch the bar, so a failed read never hides the look.
    static func resolve(needsWindow: Bool, isPreviewing: Bool, isTouched: Bool?) -> MenuBarLookVisibility {
        needsWindow && !isPreviewing && isTouched == false ? .clear : .full
    }
}
