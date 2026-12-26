//
//  ThawBarMenuBarRoom.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawAXCore
import ThawAXProvider

/// The room for the Thaw Bar inside one display's menu bar, between the Apple menu and whatever comes first after
/// it: the notch, a status item or a window manager's workspace bar. In Core Graphics screen coordinates.
nonisolated struct ThawBarMenuBarRoom: Equatable {
    private static let gap: CGFloat = 8

    var slot: ClosedRange<CGFloat>
    /// The app menus inside the slot, which the bar takes the place of.
    var coveredMenus: CGRect

    /// titles start with the Apple menu; taken holds the frames of everything else in the menu bar.
    static func find(titles: [MenuBarTitleFrame], menuBar: CGRect, notch: CGRect?, taken: [CGRect]) -> Self? {
        // Accessibility can report a second display's menus in that display's own coordinates.
        let isOffDisplay = titles.first.map { !(menuBar.minX ... menuBar.maxX ~= $0.frame.midX) } ?? false
        let titles = isOffDisplay
            ? titles.map { MenuBarTitleFrame(role: $0.role, frame: $0.frame.offsetBy(dx: menuBar.minX, dy: 0)) }
            : titles
        guard let menus = ApplicationMenuCoverPolicy.coverRect(forOrderedTitles: titles) else { return nil }
        let start = menus.minX
        let obstacles = taken.filter { !$0.isEmpty && $0.intersects(menuBar) && $0.maxX > start }.map { $0.minX - gap }
        // With nothing known on the right, the bar keeps to its own half.
        let end = min(obstacles.min() ?? menuBar.midX, notch?.minX ?? menuBar.maxX)
        guard end > start else { return nil }
        return Self(
            slot: start ... end,
            coveredMenus: CGRect(x: start, y: menuBar.minY, width: min(menus.maxX, end) - start, height: menuBar.height)
        )
    }

    /// macOS draws items about to come back before the first.
    static func reserving(_ width: CGFloat, before items: [CGRect], in menuBar: CGRect) -> [CGRect] {
        guard width > 0, let first = items.filter({ $0.intersects(menuBar) }).min(by: { $0.minX < $1.minX }) else { return items }
        return items + [CGRect(x: first.minX - width, y: first.minY, width: width, height: first.height)]
    }

    @MainActor
    private static func hasMenuBar(on screen: NSScreen, _ menuBarManager: MenuBarManager) -> Bool {
        !menuBarManager.isMenuBarHiddenBySystem
            && !menuBarManager.isMenuBarHiddenBySystemUserDefaults
            && screen.isSystemMenuBarVisible()
    }

    /// live(on:appState:), without holding the main thread while the app in front answers.
    @MainActor
    static func read(on screen: NSScreen, appState: AppState) async -> Self? {
        guard hasMenuBar(on: screen, appState.menuBarManager) else { return nil }
        let titles = await screen.readApplicationMenuTitles()
        return live(on: screen, appState: appState, titles: titles)
    }

    @MainActor
    static func live(on screen: NSScreen, appState: AppState, titles: [MenuBarTitleFrame]? = nil) -> Self? {
        let menuBarManager = appState.menuBarManager
        guard hasMenuBar(on: screen, menuBarManager) else { return nil }
        let display = CGDisplayBounds(screen.displayID)
        let menuBar = CGRect(x: display.minX, y: display.minY, width: display.width, height: screen.getMenuBarHeightEstimate())

        let itemManager = appState.itemManager
        let notDrawn = itemManager.itemsNotShownOnBarTags
        let items = itemManager.managedItems(for: .visible).filter { !notDrawn.contains($0.tag) }
        let overflowControls = menuBarManager.sectionController.nativeOverflowControlBounds(on: screen.displayID)
        let ownerPIDs = WorkspaceBarFollow.runningOwnerPIDs()
        let workspaceBars = ownerPIDs.isEmpty ? [] : WorkspaceBarWindows.frames(
            in: WindowInfo.createWindows(option: .onScreen),
            ownerPIDs: ownerPIDs,
            menuBar: menuBar
        )
        let covered = itemManager.coveredBar
        let shown = covered?.itemFrames(on: screen.displayID)
            ?? reserving(covered?.awayWidth(besides: items) ?? 0, before: items.map(\.bounds), in: menuBar) + overflowControls
        return find(
            titles: titles ?? screen.applicationMenuTitles(),
            menuBar: menuBar,
            notch: screen.frameOfNotch,
            taken: shown + workspaceBars
        )
    }
}

extension NSScreen {
    /// The titles in this display's menu bar, the Apple menu first; empty when they can't be read.
    func applicationMenuTitles() -> [MenuBarTitleFrame] {
        guard let menuBar = displayedApplicationMenuBar() ?? owningApplicationMenuBar() else { return [] }
        return MenuBarTitleFrame.read(AXHelpers.children(for: menuBar), budget: .milliseconds(300)) { child in
            // A timeout set on the app doesn't reach its children.
            child.setMessagingTimeout(0.1)
            return AXHelpers.roleString(for: child)
        } frame: { child in
            AXHelpers.frame(for: child)
        }
    }
}

nonisolated extension MenuBarTitleFrame {
    /// The menu titles among children, in order. Empty when one can't be read or the reads outlast budget: each is
    /// a call into another app that Thaw waits for, and a missing title would pass the next one off as the Apple menu.
    static func read<Child>(
        _ children: [Child],
        budget: Duration,
        now: () -> ContinuousClock.Instant = { .now },
        role: (Child) -> String?,
        frame: (Child) -> CGRect?
    ) -> [Self] {
        guard children.count <= AXHelpers.applicationMenuChildLimit else { return [] }
        let deadline = now() + budget
        var titles: [Self] = []
        for child in children {
            guard now() < deadline, let role = role(child) else { return [] }
            guard ApplicationMenuCoverPolicy.titleRoles.contains(role) else { continue }
            guard let frame = frame(child) else { return [] }
            titles.append(Self(role: role, frame: frame))
        }
        return now() < deadline ? titles : []
    }
}
