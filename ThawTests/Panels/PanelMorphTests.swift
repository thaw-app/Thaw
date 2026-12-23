//
//  PanelMorphTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import ThawBar

/// Equal within half a point, as drawing rounds.
private func isNear(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
    [lhs.minX - rhs.minX, lhs.minY - rhs.minY, lhs.maxX - rhs.maxX, lhs.maxY - rhs.maxY].allSatisfy { abs($0) < 0.5 }
}

/// In AppKit coordinates, so an origin above the final frame is toward the menu bar.
@Suite("Panel morph start")
struct PanelMorphStartTests {
    @Test(
        "The glass starts unseen inside its final frame, on its origin's side and never squeezed flat, or scaled about its centre without one",
        arguments: [
            (nil, CGRect(x: 116, y: 108, width: 368, height: 184)),
            // The Thaw icon far above and to the right, as it is from search: the top right corner.
            (CGRect(x: 900, y: 600, width: 30, height: 24), CGRect(x: 400, y: 250, width: 100, height: 50)),
            // A point on the menu bar's lower edge, where the Thaw Bar opens from: the top, under the point.
            (CGRect(x: 200, y: 300, width: 0, height: 0), CGRect(x: 150, y: 250, width: 100, height: 50)),
            // The same edge past the left end: held at the left.
            (CGRect(x: 20, y: 300, width: 0, height: 0), CGRect(x: 100, y: 250, width: 100, height: 50)),
            // An origin larger than the panel: the whole frame.
            (CGRect(x: 0, y: 0, width: 900, height: 900), CGRect(x: 100, y: 100, width: 400, height: 200)),
        ] as [(CGRect?, CGRect)]
    )
    func start(origin: CGRect?, expected: CGRect) {
        let start = PanelMorph.start(from: origin, to: CGRect(x: 100, y: 100, width: 400, height: 200))
        #expect(isNear(start.frame, expected))
        #expect(start.opacity == 0)
    }

    @Test(
        "A window full of content starts a little smaller, about the point nearest its origin",
        arguments: [
            // No origin: about the centre, as start does.
            (nil, CGRect(x: 116, y: 108, width: 368, height: 184)),
            // An icon above the right half: the top edge under it stays put.
            (CGRect(x: 390, y: 310, width: 20, height: 20), CGRect(x: 124, y: 116, width: 368, height: 184)),
            // An origin past the left end: the left edge stays put.
            (CGRect(x: 20, y: 200, width: 0, height: 0), CGRect(x: 100, y: 108, width: 368, height: 184)),
        ] as [(CGRect?, CGRect)]
    )
    func settling(origin: CGRect?, expected: CGRect) {
        let start = PanelMorph.settling(toward: origin, to: CGRect(x: 100, y: 100, width: 400, height: 200))
        #expect(isNear(start.frame, expected))
        #expect(start.opacity == 0)
    }

    @Test("A panel with no size yet is left untransformed")
    func emptyFinalIsIdentity() {
        #expect(PanelMorph.start(from: nil, to: .zero).transform(from: .zero).isIdentity)
    }
}

/// On a panel far off every screen, with the delayed steps run when a test chooses.
@MainActor
@Suite("Panel morph animator", .serialized)
struct PanelMorphAnimatorTests {
    final class Panel: NSPanel, MorphingPanel {
        final class FlippedView: NSView {
            override var isFlipped: Bool { true }
        }

        var steps: [@MainActor () -> Void] = []
        var reducesMotion = false
        lazy var morph = PanelMorphAnimator(
            window: self,
            reduceMotion: { [unowned self] in reducesMotion },
            schedule: { [unowned self] _, step in steps.append(step) }
        )

        init(flipped: Bool = false) {
            let offScreen = CGRect(x: -20000, y: -20000, width: 200, height: 60)
            super.init(contentRect: offScreen, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            hasShadow = true
            contentView = flipped ? FlippedView() : NSView()
        }

        func open(from origin: CGRect? = nil) {
            morph.present(from: origin, glass: frame) { orderFrontRegardless() }
        }

        func runSteps() {
            let due = steps
            steps = []
            due.forEach { $0() }
        }
    }

    @Test("Closing lets clicks through and drops the shadow at once, ignores a second close, and ends ordered out as it was")
    func closeEndsOrderedOut() {
        let panel = Panel()
        defer { panel.orderOut(nil) }
        var finished = 0
        panel.morph.dismiss(glass: panel.frame) { finished += 1 }
        #expect(finished == 1, "A window that isn't shown finishes at once")

        panel.open()
        panel.runSteps()
        panel.morph.dismiss(glass: panel.frame) { finished += 1 }
        panel.morph.dismiss(glass: panel.frame) { finished += 1 }
        #expect(panel.morph.isClosing && panel.isVisible && panel.ignoresMouseEvents && !panel.hasShadow)
        #expect(finished == 1)

        panel.runSteps()
        #expect(!panel.morph.isClosing && !panel.isVisible && !panel.ignoresMouseEvents && panel.hasShadow)
        #expect(finished == 2)
    }

    @Test("Opening while closing turns around: clicks come back at once, the shadow once the glass settles, and the close never ends")
    func reopenTurnsAround() {
        let panel = Panel()
        defer { panel.orderOut(nil) }
        var finished = false
        panel.open()
        panel.morph.dismiss(glass: panel.frame) { finished = true }
        panel.open()
        #expect(!panel.morph.isClosing && panel.isVisible && !panel.ignoresMouseEvents && !panel.hasShadow)

        panel.runSteps()
        #expect(panel.isVisible && panel.hasShadow && !finished)
    }

    @Test("A shadow changed while the glass moves is kept for when it settles", arguments: [false, true])
    func shadowChangedMidMotion(hasShadow: Bool) {
        let panel = Panel()
        defer { panel.orderOut(nil) }
        panel.hasShadow = !hasShadow
        panel.open()
        panel.morph.setShadow(hasShadow)
        #expect(!panel.hasShadow)

        panel.runSteps()
        #expect(panel.hasShadow == hasShadow)
        panel.morph.setShadow(!hasShadow)
        #expect(panel.hasShadow != hasShadow)
    }

    @Test("Under Reduce Motion the glass only fades", arguments: [false, true])
    func reduceMotionOnlyFades(reducesMotion: Bool) throws {
        let panel = Panel()
        defer { panel.orderOut(nil) }
        panel.reducesMotion = reducesMotion
        panel.open()
        let keys = try #require(panel.contentView?.layer?.animationKeys())
        #expect(keys.contains("panelMorph.opacity"))
        #expect(keys.contains("panelMorph.transform") == !reducesMotion)
    }

    @Test("On screen the glass starts on its origin's side, however the views are flipped or backed", arguments: [false, true], [false, true])
    func startIsOnTheOriginsSide(flipped: Bool, layerBackedFrame: Bool) throws {
        let panel = Panel(flipped: flipped)
        defer { panel.orderOut(nil) }
        panel.contentView?.superview?.wantsLayer = layerBackedFrame
        let origin = CGRect(x: panel.frame.maxX, y: panel.frame.maxY + 20, width: 0, height: 0)
        panel.open(from: origin)

        let view = try #require(panel.contentView)
        let frameView = try #require(view.superview)
        let layer = try #require(view.layer)
        let animation = try #require(layer.animation(forKey: "panelMorph.transform") as? CABasicAnimation)
        layer.transform = try #require(animation.fromValue as? NSValue).caTransform3DValue
        defer { layer.transform = CATransform3DIdentity }
        let inLayer = view.convert(panel.convertFromScreen(panel.frame), from: nil)
        let drawn = panel.convertToScreen(frameView.convert(layer.convert(inLayer, to: frameView.layer), to: nil))
        #expect(isNear(drawn, PanelMorph.settling(toward: origin, to: panel.frame).frame))
    }

    @Test("Waiting for a closing panel ends at once: it takes no input any more")
    func waitingEndsWhileClosing() async {
        let panel = Panel()
        defer { panel.orderOut(nil) }
        panel.open()
        panel.morph.dismiss(glass: panel.frame) {}

        let start = ContinuousClock.now
        await panel.waitUntilClosed(timeout: .seconds(30))
        #expect(panel.isVisible)
        #expect(ContinuousClock.now - start < .seconds(5))
    }
}
