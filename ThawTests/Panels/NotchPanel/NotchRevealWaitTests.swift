//
//  NotchRevealWaitTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw
import ThawBar

/// How the notch panel's body grows out of the bar, and how long the panel waits for it.
@MainActor
@Suite("Notch reveal wait")
struct NotchRevealWaitTests {
    @Test("The wait matches the shared close duration, and Reduce Motion skips it")
    func waitFollowsReduceMotion() {
        #expect(NotchMetrics.revealWait(reduceMotion: false) == .seconds(PanelMorph.closeDuration))
        #expect(NotchMetrics.revealWait(reduceMotion: true) == .zero)
        _ = NotchMetrics.revealWait()
    }

    @Test("Growing and retracting use different animations")
    func curveFollowsDirection() {
        #expect(PanelMorph.animation(opening: true) != PanelMorph.animation(opening: false))
    }

    @Test("The body grows out of the bar's underside, under its own middle, which follows the item", arguments: [0, -80, 120])
    func bodyGrowsFromTheBar(offset: CGFloat) {
        let widget = NotchClockWidget()
        let presentation = NotchPresentation(
            id: widget.id, widget: widget, itemWindowID: 1,
            bodySize: CGSize(width: 240, height: 80), bodyOffset: offset,
            panelFrame: CGRect(x: 0, y: 0, width: 600, height: 120)
        )
        let body = presentation.bodyFrame
        let start = presentation.start
        #expect(body.midX == 300 + offset && body.minY == 0 && body.size == presentation.bodySize)
        #expect(start.frame.midX == body.midX && start.frame.minY == 0)
        #expect(start.frame.width < body.width && start.opacity == 0)
    }
}
