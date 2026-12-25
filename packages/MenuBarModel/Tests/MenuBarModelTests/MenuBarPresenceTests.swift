//
//  MenuBarPresenceTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
@testable import MenuBarModel
import Testing

/// Window lists of a Mac with two displays, Dec 22, while another app went full screen on one of them.
@Suite("Where the menu bar is")
struct MenuBarPresenceTests {
    private let first = CGRect(x: 0, y: 0, width: 1680, height: 1050)
    private let second = CGRect(x: 1680, y: 0, width: 1920, height: 1080)

    private func bar(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, layer: Int = 24, owner: String = "Window Server") -> WindowInfo {
        WindowInfo(windowID: 1, ownerPID: 1, bounds: CGRect(x: x, y: y, width: width, height: 30), layer: layer, ownerName: owner)
    }

    @Test("Each display has its own bar")
    func twoBars() {
        let windows = [bar(1680, 0, 1920), bar(0, 0, 1680)]
        #expect(MenuBarPresence.barFrame(in: windows, display: first)?.minX == 0)
        #expect(MenuBarPresence.barFrame(in: windows, display: second)?.minX == 1680)
    }

    @Test("Following the bars describes every window again only when one came or went")
    func following() {
        func window(_ id: CGWindowID, x: CGFloat = 0, layer: Int = 24, owner: String = "Window Server") -> WindowInfo {
            WindowInfo(windowID: id, ownerPID: 1, bounds: CGRect(x: x, y: 0, width: 1680, height: 30), layer: layer, ownerName: owner)
        }
        var windows = [window(1), window(2, layer: 0, owner: "Finder")]
        var described = [[CGWindowID]]()
        var follower = MenuBarPresence.Follower(list: { windows.map(\.windowID) }, describe: { ids in
            described.append(ids)
            return windows.filter { ids.contains($0.windowID) }
        })
        #expect(follower.bars().map(\.windowID) == [1])
        windows[0] = window(1, x: -400)
        #expect(follower.bars().map(\.frame.minX) == [-400], "A sliding bar is still followed")
        #expect(described == [[1, 2], [1]])

        windows.append(window(3, x: 1680))
        #expect(follower.bars().map(\.windowID) == [1, 3])
        windows = [window(2, layer: 0, owner: "Finder")]
        #expect(follower.bars().isEmpty)
        #expect(follower.bars().isEmpty)
        #expect(described == [[1, 2], [1], [1, 2, 3], [2]], "Without a bar there is nothing to describe")
    }

    @Test("A bar macOS left undescribed is asked for again at the next look")
    func incompleteDescription() {
        let windows = [CGWindowID(1), 2].map {
            WindowInfo(windowID: $0, ownerPID: 1, bounds: CGRect(x: 0, y: 0, width: 1680, height: 30), layer: $0 == 1 ? 24 : 0, ownerName: "Window Server")
        }
        var isBarReadable = false
        var follower = MenuBarPresence.Follower(list: { [1, 2] }, describe: { _ in isBarReadable ? windows : [windows[1]] })
        #expect(follower.bars().isEmpty)
        isBarReadable = true
        #expect(follower.bars().map(\.windowID) == [1])
    }

    @Test("Full screen takes the bar of its own display only")
    func fullScreen() {
        let windows = [bar(0, 0, 1680)]
        #expect(MenuBarPresence.barFrame(in: windows, display: first) != nil)
        #expect(MenuBarPresence.barFrame(in: windows, display: second) == nil)
    }

    @Test("A bar sliding up is followed, one sliding off with its Space is not")
    func sliding() {
        #expect(MenuBarPresence.barFrame(in: [bar(0, -13, 1680)], display: first)?.minY == -13)
        #expect(MenuBarPresence.barFrame(in: [bar(0, -30, 1680)], display: first) == nil)
        #expect(MenuBarPresence.barFrame(in: [bar(-551, 0, 1680)], display: first) == nil)
    }

    /// Window lists of a switch to full screen and of one between desktops, Dec 22, 21:00.
    @Test("The bar of another desktop is followed in, that of a full-screen Space is not")
    func incoming() {
        func window(_ id: CGWindowID, _ x: CGFloat, backdrop: Bool = false) -> WindowInfo {
            let layer = backdrop ? Int(CGWindowLevelForKey(.desktopWindow)) + 1 : 24
            return WindowInfo(windowID: id, ownerPID: 1, bounds: CGRect(x: x, y: 0, width: 1680, height: 30), layer: layer, ownerName: backdrop ? "WindowManager" : "Window Server")
        }
        func incoming(_ windows: [WindowInfo], others: Set<CGWindowID> = []) -> CGFloat? {
            MenuBarPresence.incoming(on: first, home: 6, others: others, among: MenuBarPresence.bars(in: windows))?.minX
        }
        #expect(incoming([window(6, -551), window(70, 1193), window(71, 1193, backdrop: true)]) == nil)
        #expect(incoming([window(6, -551), window(70, 1193)]) == 1193)
        #expect(incoming([window(70, 0)]) == 0)
        #expect(incoming([window(6, 0), window(70, 1500)]) == nil)
        #expect(incoming([window(6, -551), window(9, 1600)], others: [9]) == nil)
    }

    @Test("The bar of a display above or below is not one coming in", arguments: [-1050.0, 1050])
    func stackedDisplay(y: Double) {
        #expect(MenuBarPresence.incoming(on: first, home: 6, others: [], among: MenuBarPresence.bars(in: [bar(0, y, 1680)])) == nil)
    }

    @Test("Other windows at the top are not the bar")
    func others() {
        #expect(MenuBarPresence.barFrame(in: [bar(0, 0, 1680, layer: 26), bar(0, 0, 1680, owner: "App"), bar(0, 0, 400)], display: first) == nil)
    }
}
