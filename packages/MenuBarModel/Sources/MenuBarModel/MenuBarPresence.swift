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

    /// Follows the bars from look to look. Describing every window on screen is the slow part, so it is
    /// done again only when a window came or went; until then only the bars' own windows are described.
    public struct Follower {
        private let list: () -> [CGWindowID]
        private let describe: ([CGWindowID]) -> [WindowInfo]
        private var listed: Set<CGWindowID>?
        private var barWindows: [CGWindowID] = []

        public init() {
            self.init(list: { Bridging.getWindowList(option: .onScreen) }, describe: WindowInfo.createWindows(from:))
        }

        init(list: @escaping () -> [CGWindowID], describe: @escaping ([CGWindowID]) -> [WindowInfo]) {
            self.list = list
            self.describe = describe
        }

        public mutating func bars() -> [Bar] {
            let windowIDs = list()
            let onScreen = Set(windowIDs)
            if onScreen == listed {
                guard !barWindows.isEmpty else { return [] }
                let windows = describe(barWindows)
                if windows.count == barWindows.count { return MenuBarPresence.bars(in: windows) }
            }
            let windows = describe(windowIDs)
            barWindows = windows.filter { isBar($0) || isFullscreenBackdrop($0) }.map(\.windowID)
            // A window left undescribed may be a bar, so the next look asks for all of them again.
            listed = windows.count == windowIDs.count ? onScreen : nil
            return MenuBarPresence.bars(in: windows)
        }
    }

    private static func isBar(_ window: WindowInfo) -> Bool {
        window.layer == Int(CGWindowLevelForKey(.mainMenuWindow)) && window.ownerName == "Window Server"
    }

    private static func isFullscreenBackdrop(_ window: WindowInfo) -> Bool {
        window.layer == Int(CGWindowLevelForKey(.desktopWindow)) + 1 && window.ownerName == "WindowManager"
    }

    public static func bars() -> [Bar] {
        bars(in: WindowInfo.createWindows(option: .onScreen))
    }

    static func bars(in windows: [WindowInfo]) -> [Bar] {
        let backdrops = windows.filter(isFullscreenBackdrop).map(\.bounds)
        return windows.filter(isBar).map { window in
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
            isBar(window)
                // During a switch of Spaces the bar slides sideways with them, and is no place for a cover.
                && abs(window.bounds.minX - display.minX) < 1 && abs(window.bounds.width - display.width) < 1
                && window.bounds.minY > display.minY - window.bounds.height && window.bounds.minY < display.minY + 1
        }?.bounds
    }
}
