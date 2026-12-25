//
//  MenuBarPresence.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// macOS draws one bar window per display, which leaves the list while the bar is hidden.
public enum MenuBarPresence {
    /// Nil while the display shows no bar.
    public static func barFrame(on displayID: CGDirectDisplayID) -> CGRect? {
        barFrames(among: [displayID])[displayID]
    }

    public static func barFrames(among displays: [CGDirectDisplayID]) -> [CGDirectDisplayID: CGRect] {
        let windows = WindowInfo.createWindows(option: .onScreen)
        return Dictionary(uniqueKeysWithValues: displays.compactMap { display in
            barFrame(in: windows, display: CGDisplayBounds(display)).map { (display, $0) }
        })
    }

    /// Each Space has its own bar, and during a switch two of a display's are in sight.
    public struct Bar: Equatable, Sendable {
        public let windowID: CGWindowID
        public let frame: CGRect
        /// Such a bar shows no items until the pointer asks for it.
        public let isFullscreen: Bool
    }

    public static func bars() -> [Bar] {
        bars(in: WindowInfo.createWindows(option: .onScreen))
    }

    static func bars(in windows: [WindowInfo]) -> [Bar] {
        let backdrops = windows.filter { $0.layer == Int(CGWindowLevelForKey(.desktopWindow)) + 1 && $0.ownerName == "WindowManager" }.map(\.bounds)
        return windows.filter { $0.layer == Int(CGWindowLevelForKey(.mainMenuWindow)) && $0.ownerName == "Window Server" }.map { window in
            let isFullscreen = backdrops.contains { abs($0.minX - window.bounds.minX) < 2 && abs($0.width - window.bounds.width) < 1 }
            return Bar(windowID: window.windowID, frame: window.bounds, isFullscreen: isFullscreen)
        }
    }

    public static func frame(of display: CGRect, among bars: [Bar]) -> CGRect? {
        bars.map(\.frame).first { frame in
            abs(frame.minX - display.minX) < 1 && abs(frame.width - display.width) < 1 && isAtTop(frame, of: display)
        }
    }

    /// Also while it slides up out of sight.
    private static func isAtTop(_ frame: CGRect, of display: CGRect) -> Bool {
        frame.minY > display.minY - frame.height && frame.minY < display.minY + 1
    }

    /// `others` are the bars of other displays, which can come close to this one.
    public static func incoming(on display: CGRect, home: CGWindowID, others: Set<CGWindowID>, among bars: [Bar]) -> CGRect? {
        let homeFrame = bars.first { $0.windowID == home }?.frame
        // While its own bar is in place, nothing else can come in.
        if let homeFrame, abs(homeFrame.minX - display.minX) < 1 { return nil }
        return bars.filter { bar in
            bar.windowID != home && !others.contains(bar.windowID) && !bar.isFullscreen && abs(bar.frame.width - display.width) < 1
                && abs(bar.frame.minX - display.minX) < display.width && isAtTop(bar.frame, of: display) && bar.frame != homeFrame
        }.min { abs($0.frame.minX - display.minX) < abs($1.frame.minX - display.minX) }?.frame
    }

    static func barFrame(in windows: [WindowInfo], display: CGRect) -> CGRect? {
        windows.first { window in
            window.layer == Int(CGWindowLevelForKey(.mainMenuWindow)) && window.ownerName == "Window Server"
                // During a switch of Spaces the bar slides sideways with them, and is no place for a cover.
                && abs(window.bounds.minX - display.minX) < 1 && abs(window.bounds.width - display.width) < 1
                && window.bounds.minY > display.minY - window.bounds.height && window.bounds.minY < display.minY + 1
        }?.bounds
    }
}
