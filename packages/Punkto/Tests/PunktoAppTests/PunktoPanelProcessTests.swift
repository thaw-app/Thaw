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
}
