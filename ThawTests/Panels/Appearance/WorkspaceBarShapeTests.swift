//
//  WorkspaceBarShapeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Split shape around a workspace bar")
struct WorkspaceBarShapeTests {
    private nonisolated static let owner: pid_t = 42
    private nonisolated static let bar = CGRect(x: 1700, y: 3, width: 200, height: 24)
    /// A second display, so a mix-up between screen and view coordinates shows.
    private let menuBar = CGRect(x: 1000, y: 0, width: 1600, height: 30)

    private nonisolated static func window(_ bounds: CGRect = bar, pid: pid_t = owner, layer: Int = 101, isOnScreen: Bool = true) -> WindowInfo {
        WindowInfo(windowID: 1, ownerPID: pid, bounds: bounds, layer: layer, isOnScreen: isOnScreen)
    }

    private func frames(_ windows: [WindowInfo]) -> [CGRect] {
        WorkspaceBarWindows.frames(in: windows, ownerPIDs: [Self.owner], menuBar: menuBar)
    }

    @Test("A known owner's window inside the menu bar is found")
    func findsBar() {
        #expect(frames([Self.window()]) == [Self.bar])
    }

    @Test("Windows that aren't a bar in this menu bar are left out", arguments: [
        window(pid: 7),
        window(layer: 25),
        window(isOnScreen: false),
        window(CGRect(x: 1700, y: 34, width: 200, height: 24)),
        window(CGRect(x: 1700, y: 0, width: 200, height: 300)),
        window(CGRect(x: 200, y: 3, width: 200, height: 24)),
        window(CGRect(x: 1000, y: 0, width: 1600, height: 30)),
    ])
    func ignoresOtherWindows(_ window: WindowInfo) {
        #expect(frames([window]).isEmpty)
    }

    private func pills(leadingWidth: CGFloat) -> MenuBarSplitPillGeometry.PillBounds {
        .init(
            leading: CGRect(x: 0, y: 5, width: leadingWidth, height: 30),
            status: .init(trailing: CGRect(x: 1200, y: 5, width: 400, height: 30))
        )
    }

    private func barPills(avoiding pills: MenuBarSplitPillGeometry.PillBounds) -> [CGRect] {
        MenuBarSplitPillGeometry.workspaceBarPills(
            [Self.bar], in: CGRect(x: 0, y: 5, width: 1600, height: 30), screenFrame: menuBar, outset: 4, avoiding: pills
        )
    }

    @Test("The bar gets a pill of its own between the other two")
    func drawsThirdPill() throws {
        var pills = pills(leadingWidth: 300)
        pills.workspaceBars = barPills(avoiding: pills)
        #expect(pills.workspaceBars == [CGRect(x: 696, y: 5, width: 208, height: 30)])

        let screen = try #require(NSScreen.screens.first)

        let round = MenuBarFullShapeInfo(leadingEndCap: .round, trailingEndCap: .round)
        let path = MenuBarShapePathBuilder.splitShapePath(
            pills, info: .init(leading: round, trailing: round),
            in: CGRect(x: 0, y: 5, width: 1600, height: 30), leftMargin: 0, rightMargin: 0, screen: screen
        )
        #expect(MenuBarLiquidGlassGeometry.componentBounds(of: path.cgPath).count == 3)
        #expect(path.contains(CGPoint(x: 800, y: 20)))
        #expect(!path.contains(CGPoint(x: 500, y: 20)))
    }

    @Test("A bar the app menus reach gets no pill")
    func skipsOverlap() {
        #expect(barPills(avoiding: pills(leadingWidth: 750)).isEmpty)
    }

    @Test("The follower reports the bar, its resize and its owner quitting")
    func follows() async {
        let wide = CGRect(x: 1650, y: 3, width: 300, height: 24)
        let (sleeps, wake) = AsyncStream.makeStream(of: Void.self)
        let (changes, report) = AsyncStream.makeStream(of: [CGRect].self)
        var pids: Set<pid_t> = [Self.owner]
        let windows = WindowBox([Self.window()])
        let follow = WorkspaceBarFollow(
            menuBar: { menuBar },
            ownerPIDs: { pids },
            readWindows: { await windows.value },
            sleep: { _ in
                var iterator = sleeps.makeAsyncIterator()
                await iterator.next()
                try Task.checkCancellation()
            },
            onChange: { report.yield($0) }
        )
        var reported = changes.makeAsyncIterator()

        follow.ownersChanged()
        #expect(await reported.next() == [Self.bar])

        windows.value = [Self.window(wide)]
        wake.yield()
        #expect(await reported.next() == [wide])

        pids = []
        follow.ownersChanged()
        #expect(await reported.next() == [])
    }
}

@MainActor
private final class WindowBox {
    var value: [WindowInfo]

    init(_ value: [WindowInfo]) {
        self.value = value
    }
}
