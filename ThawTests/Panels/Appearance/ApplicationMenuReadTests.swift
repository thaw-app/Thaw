//
//  ApplicationMenuReadTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw
import ThawAXCore

@Suite("Application menus read by the helper")
struct ApplicationMenuReadTests {
    private static func child(_ x: CGFloat, role: String? = "AXMenuBarItem", isEnabled: Bool = true) -> AXMenuBarChild {
        AXMenuBarChild(role: role, frame: CGRect(x: x, y: 0, width: 40, height: 30), isEnabled: isEnabled)
    }

    @Test("The menus' frame joins the enabled titles and starts where the display does")
    func menuFrame() {
        let children = [Self.child(10), Self.child(50), Self.child(90, isEnabled: false), Self.child(900, role: "AXGroup")]
        #expect(AXMenuBarChild.menuFrame(of: children, displayMinX: 1680) == CGRect(x: 1680, y: 0, width: 80, height: 30))
        #expect(AXMenuBarChild.menuFrame(of: [Self.child(900, role: "AXGroup")], displayMinX: 0) == nil)
    }

    @Test("Titles keep their order, and one that didn't answer leaves none")
    func titles() {
        let apple = Self.child(10)
        let file = Self.child(50, isEnabled: false)
        #expect(AXMenuBarChild.titles(among: [apple, Self.child(900, role: "AXGroup"), file]).map(\.frame.minX) == [10, 50])
        #expect(AXMenuBarChild.titles(among: [Self.child(10, role: nil), file]).isEmpty)
        #expect(AXMenuBarChild.titles(among: [AXMenuBarChild(role: "AXMenuBarItem", frame: nil, isEnabled: true), file]).isEmpty)
    }

    @MainActor
    @Test("A display's menus come from the helper's answer, and an app too slow to answer leaves none")
    func helperAnswers() async throws {
        let screen = try #require(NSScreen.main ?? NSScreen.screens.first)
        let children = [Self.child(10), Self.child(50)]
        var points: [CGPoint] = []
        let frame = await screen.readApplicationMenuFrame { point, _ in
            points.append(point)
            return .children(children)
        }
        #expect(frame == CGRect(x: screen.frame.minX, y: 0, width: 80, height: 30))
        #expect(points == [screen.applicationMenuPoint])
        #expect(await screen.readApplicationMenuTitles { _, _ in .children(children) }.map(\.frame.minX) == [10, 50])
        #expect(await screen.readApplicationMenuFrame { _, _ in .unreadable } == nil)
        #expect(await screen.readApplicationMenuTitles { _, _ in .unreadable }.isEmpty)
    }
}

@Suite("Application menu frame of the shape")
@MainActor
struct MenuBarApplicationMenuFrameTests {
    /// Reads that wait until the test answers them, in the order they started.
    @MainActor
    private final class Reads {
        private(set) var waiting: [CheckedContinuation<CGRect?, Never>] = []

        func read(_: NSScreen) async -> CGRect? {
            await withCheckedContinuation { waiting.append($0) }
        }

        func wait(for count: Int) async {
            while waiting.count < count { await Task.yield() }
        }
    }

    private static func menus(_ width: CGFloat) -> CGRect {
        CGRect(x: 0, y: 0, width: width, height: 30)
    }

    @Test("A read's answer sets the frame and where the captured items start")
    func refresh() async throws {
        let screen = try #require(NSScreen.screens.first)
        let reads = Reads()
        let menus = MenuBarApplicationMenuFrame(read: reads.read)
        menus.refresh(on: screen)
        await reads.wait(for: 1)
        #expect(menus.frame == nil)
        reads.waiting[0].resume(returning: Self.menus(500))
        await yieldUntil { menus.captureEnd == 500 }
        #expect(menus.frame == Self.menus(500))
    }

    @Test("An answer that comes after the menus' owner changed, or after a later read, is dropped")
    func oldAnswers() async throws {
        let screen = try #require(NSScreen.screens.first)
        let reads = Reads()
        let menus = MenuBarApplicationMenuFrame(read: reads.read)
        menus.refresh(on: screen)
        await reads.wait(for: 1)
        menus.track(on: screen, wanted: false)
        menus.refresh(on: screen)
        await reads.wait(for: 2)
        reads.waiting[1].resume(returning: Self.menus(300))
        await yieldUntil { menus.captureEnd == 300 }
        reads.waiting[0].resume(returning: Self.menus(800))
        for _ in 0 ..< 20 { await Task.yield() }
        #expect(menus.frame == Self.menus(300))
        #expect(menus.captureEnd == 300)
    }
}
