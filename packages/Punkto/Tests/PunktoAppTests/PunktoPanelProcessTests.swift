//
//  PunktoPanelProcessTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
@testable import PunktoApp
import Testing

struct PunktoPanelProcessTests {
    @Test
    func `the panel process finds the anchor the menu bar process gave it`() {
        let arguments = ["/Applications/Punkto.app/Contents/MacOS/Punkto"]
            + PunktoPanelProcess.arguments(anchor: NSPoint(x: 1204.5, y: 1087))
        #expect(PunktoPanelProcess.anchor(in: arguments) == NSPoint(x: 1204.5, y: 1087))
    }

    @Test
    func `a launch without a usable anchor runs the menu bar process`() {
        #expect(PunktoPanelProcess.anchor(in: ["/Applications/Punkto.app/Contents/MacOS/Punkto"]) == nil)
        #expect(PunktoPanelProcess.anchor(in: ["Punkto", "--panel", "12"]) == nil)
        #expect(PunktoPanelProcess.anchor(in: ["Punkto", "--panel", "left", "12"]) == nil)
    }

    @Test(arguments: [false, true])
    func `a sidebar's cards keep the screen's margin, and its window is wider by their bleed`(rightToLeft: Bool) {
        let visible = NSRect(x: 0, y: 0, width: 1512, height: 944)
        let item = NSRect(x: 1204, y: 944, width: 0, height: 0)
        let frame = PunktoPanelProcess.frame(.sidebar, under: item, in: visible, rightToLeft: rightToLeft)
        let window = frame.frame(for: CGSize(width: PanelMetrics.columnWidth, height: 400))
        let cards = window.insetBy(dx: PanelMetrics.cardBleed, dy: 0)
        #expect(cards.width == PanelMetrics.sidebarWidth)
        #expect(rightToLeft ? cards.minX == visible.minX + PanelFrame.screenMargin : cards.maxX == visible.maxX - PanelFrame.screenMargin)
        #expect(PunktoPanelProcess.frame(.underIcon, under: item, in: visible, rightToLeft: rightToLeft).bleed == 0)
    }

    @Test @MainActor
    func `the lists keep their default height until the screen has room for more`() {
        #expect(PanelMetrics.roomyListHeight(room: nil, rest: 250) == nil)
        #expect(PanelMetrics.roomyListHeight(room: 900, rest: nil) == nil)
        #expect(PanelMetrics.roomyListHeight(room: PanelMetrics.listHeight + 250, rest: 250) == nil)
        #expect(PanelMetrics.roomyListHeight(room: 900, rest: 250) == 650)
    }

    @Test @MainActor
    func `the panel's room ends above the Dock`() {
        let screen = NSRect(x: 0, y: 0, width: 1512, height: 944)
        let aboveDock = NSRect(x: 0, y: 70, width: 1512, height: 874)
        let item = NSRect(x: 1204, y: 944, width: 0, height: 0)
        let room = { (visible: NSRect) in PanelFrame(.underIcon, under: item, in: visible, width: PanelMetrics.width).room }
        #expect(room(aboveDock) == room(screen) - 70)
    }
}
