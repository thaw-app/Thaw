//
//  PunktoAccessGuideTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
@testable import PunktoApp
import Testing

struct PunktoAccessGuideTests {
    @Test
    func `on macOS 27.3 the guide adds Punkto with +, and widens a Choose Apps grant`() {
        #expect(PunktoAccessGuide.steps(for: .protectionOverride, limited: false) == [.clickAdd, .chooseApp, .overrideProtections, .allow])
        #expect(PunktoAccessGuide.steps(for: .protectionOverride, limited: true) == [.clickInfo, .turnOnEntireMac])
    }

    @Test
    func `before 27.3 the guide finds the switch or drags Punkto into the list`() {
        #expect(PunktoAccessGuide.steps(for: .deviceControl, limited: false) == [.findOrDrag, .turnOnSwitch])
        #expect(PunktoAccessGuide.steps(for: .accessibility, limited: false) == [.findOrDrag, .turnOnSwitch])
    }

    @Test
    func `the guide sits centered under Settings, inside the screen`() {
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let size = CGSize(width: 300, height: 100)
        let under = PunktoAccessGuide.origin(below: CGRect(x: 200, y: 300, width: 600, height: 400), size: size, in: visible)
        #expect(under == CGPoint(x: 350, y: 190))
        // Settings near the right edge: the guide stays on screen.
        let right = PunktoAccessGuide.origin(below: CGRect(x: 800, y: 300, width: 600, height: 400), size: size, in: visible)
        #expect(right.x == 690)
    }

    @Test
    func `with no room below, the guide overlaps the bottom of Settings`() {
        let visible = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let origin = PunktoAccessGuide.origin(
            below: CGRect(x: 200, y: 50, width: 600, height: 700),
            size: CGSize(width: 300, height: 100),
            in: visible
        )
        #expect(origin.y == 60)
    }

    @Test
    func `window list bounds flip into AppKit coordinates`() {
        let frame = PunktoAccessGuide.appKitFrame(fromWindowList: CGRect(x: 100, y: 50, width: 600, height: 400), mainDisplayHeight: 1000)
        #expect(frame == CGRect(x: 100, y: 550, width: 600, height: 400))
    }

    @Test
    func `the guide names the app in its title, its steps and its confirmation`() {
        #expect(PunktoAccessGuide.title(for: .protectionOverride, steps: [.clickAdd], name: "Punkto") == "Add Punkto to System & App Protection Override")
        #expect(PunktoAccessGuide.title(for: .protectionOverride, steps: [.clickInfo], name: "Punkto") == "Let Punkto control your entire Mac")
        #expect(PunktoAccessGuide.title(for: .deviceControl, steps: [.findOrDrag], name: "Punkto") == "Turn on Punkto")
        #expect(PunktoAccessGuide.text(for: .chooseApp, name: "Punkto") == "Choose Punkto.")
        #expect(PunktoAccessGuide.doneText(name: "Punkto") == "Punkto can now see your menu bar.")
    }

    /// Whether the guide waits through every one of `ticks` ticks.
    private func waits(_ ticks: Int, _ sighting: PunktoAccessGuidePatience.Sighting, _ patience: inout PunktoAccessGuidePatience) -> Bool {
        (0 ..< ticks).allSatisfy { _ in patience.count(sighting) == nil }
    }

    @Test
    func `with no Settings window the guide gives up after ten seconds`() {
        var patience = PunktoAccessGuidePatience()
        #expect(waits(40, .missing, &patience))
        #expect(patience.count(.missing) == .noWindow)
    }

    @Test
    func `with Settings left behind other apps the guide gives up after five minutes, counted again from each return`() {
        var patience = PunktoAccessGuidePatience()
        #expect(waits(1200, .behind, &patience))
        patience.count(.inFront)
        #expect(waits(1200, .behind, &patience))
        #expect(patience.count(.behind) == .notInFront)
    }

    @Test @MainActor
    func `a grant seen by both the guide and the poll is reported once`() {
        var reports = 0
        let granted = PunktoAccessibility.once { reports += 1 }
        granted()
        granted()
        #expect(reports == 1)
    }
}
