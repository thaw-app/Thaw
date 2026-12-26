//
//  PanelMorph.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// Where a panel's glass is as it starts to open and once it has closed: grown out of the place the panel
/// belongs to, so the panels read as one material changing shape rather than windows appearing.
public nonisolated struct PanelMorph: Equatable, Sendable {
    /// The glass's frame, in the space the final frame was given in.
    public var frame: CGRect
    public var opacity: Double

    /// How much smaller the glass starts when it settles into place, about its centre or the point nearest the origin.
    static let centredScale: CGFloat = 0.92
    /// From an origin, the glass starts at least this share of its final size, so its content is never squeezed flat.
    static let minimumShare: CGFloat = 0.25

    public static let openDuration: TimeInterval = 0.15
    public static let closeDuration: TimeInterval = 0.09
    /// Under Reduce Motion nothing moves or scales; the panel only fades, this long.
    public static let reducedDuration: TimeInterval = 0.1

    /// The start for a panel opening at final from origin: centred on the origin and kept inside the final
    /// frame, since a window can't draw outside itself. Without an origin, a slight scale about the centre.
    public static func start(from origin: CGRect?, to final: CGRect) -> PanelMorph {
        guard let origin else {
            let inset = (1 - centredScale) / 2
            return PanelMorph(frame: final.insetBy(dx: final.width * inset, dy: final.height * inset), opacity: 0)
        }
        let width = min(final.width, max(origin.width, final.width * minimumShare))
        let height = min(final.height, max(origin.height, final.height * minimumShare))
        let x = min(max(origin.midX - width / 2, final.minX), final.maxX - width)
        let y = min(max(origin.midY - height / 2, final.minY), final.maxY - height)
        return PanelMorph(frame: CGRect(x: x, y: y, width: width, height: height), opacity: 0)
    }

    /// The start for a window full of content: the whole glass slightly smaller, about the point of the final frame
    /// nearest the origin, so everything in it arrives together.
    public static func settling(toward origin: CGRect?, to final: CGRect) -> PanelMorph {
        guard let origin else { return start(from: nil, to: final) }
        let anchor = CGPoint(
            x: min(max(origin.midX, final.minX), final.maxX),
            y: min(max(origin.midY, final.minY), final.maxY)
        )
        let frame = CGRect(
            x: anchor.x - (anchor.x - final.minX) * centredScale,
            y: anchor.y - (anchor.y - final.minY) * centredScale,
            width: final.width * centredScale,
            height: final.height * centredScale
        )
        return PanelMorph(frame: frame, opacity: 0)
    }

    /// The transform that draws a layer laid out with its glass at final, with the glass at this frame instead.
    /// Core Animation applies a transform about the layer's anchor, given here in the same space.
    public func transform(from final: CGRect, about anchor: CGPoint = .zero) -> CGAffineTransform {
        guard final.width > 0, final.height > 0 else { return .identity }
        let scaleX = frame.width / final.width
        let scaleY = frame.height / final.height
        let fit = CGAffineTransform(scaleX: scaleX, y: scaleY)
            .concatenating(CGAffineTransform(translationX: frame.minX - final.minX * scaleX, y: frame.minY - final.minY * scaleY))
        return CGAffineTransform(translationX: anchor.x, y: anchor.y)
            .concatenating(fit)
            .concatenating(CGAffineTransform(translationX: -anchor.x, y: -anchor.y))
    }

    /// The curve for a view that grows its own shape: ThawMotion.softLanding, closing quicker than opening.
    /// Apply it with thawAnimation, which cuts it under Reduce Motion.
    @MainActor
    public static func animation(opening: Bool) -> Animation {
        var first: [Float] = [0, 0]
        var second: [Float] = [0, 0]
        ThawMotion.softLanding.getControlPoint(at: 1, values: &first)
        ThawMotion.softLanding.getControlPoint(at: 2, values: &second)
        let points = (first + second).map(Double.init)
        return .timingCurve(points[0], points[1], points[2], points[3], duration: opening ? openDuration : closeDuration)
    }
}

/// A panel that can still be on screen, closing, after it was closed.
@MainActor
public protocol MorphingPanel: NSPanel {
    var morph: PanelMorphAnimator { get }
}

/// Opens a window as glass settling out of where it belongs, and closes it back toward there. The window keeps its
/// final frame, so it takes input from its first frame; only its content layer moves. Closing gives up input at
/// once and orders the window out at the end, and opening again before then turns the glass around where it is.
@MainActor
public final class PanelMorphAnimator {
    /// Runs a step after a delay in seconds.
    public typealias Schedule = @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> Void

    private typealias LayerState = (transform: CATransform3D, opacity: Float)

    private static let settled: LayerState = (CATransform3DIdentity, 1)

    private weak var window: NSWindow?
    private let reduceMotion: @MainActor () -> Bool
    private let schedule: Schedule
    /// Where the last opening grew from, which closing returns to.
    private var origin: CGRect?
    /// Bumped by each opening and closing, so a step scheduled for an earlier one does nothing.
    private var generation = 0
    private var ignoredMouseBeforeClosing = false
    /// The window's own shadow, held off while the glass moves: the window server takes the shadow from the
    /// glass's shape when asked, and mid-motion that shape is wrong.
    private var heldShadow: Bool?

    /// On screen and closing, taking no input.
    public private(set) var isClosing = false

    public init(
        window: NSWindow,
        reduceMotion: @escaping @MainActor () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
        schedule: @escaping Schedule = { delay, step in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(delay))
                step()
            }
        }
    ) {
        self.window = window
        self.reduceMotion = reduceMotion
        self.schedule = schedule
    }

    /// Orders the window in with orderIn and eases its glass in from the point nearest origin, both in screen
    /// coordinates.
    /// An open window is left as it is. A close in flight turns around, with input restored before orderIn.
    public func present(from origin: CGRect?, glass: CGRect, orderIn: () -> Void) {
        guard let window else { return }
        let turnsAround = isClosing
        let isOpen = window.isVisible && !turnsAround
        if turnsAround {
            isClosing = false
            window.ignoresMouseEvents = ignoredMouseBeforeClosing
        }
        if !isOpen {
            generation += 1
            self.origin = origin
        }
        orderIn()
        guard !isOpen, let layer = contentLayer(of: window) else { return }
        let generation = generation
        holdShadow(of: window)
        let duration = run(layer, to: Self.settled, from: startState(glass: glass, in: window, layer: layer), opening: true)
        schedule(duration) { [self, window] in
            guard self.generation == generation else { return }
            releaseShadow(of: window)
            window.invalidateShadow()
        }
    }

    /// Shrinks the glass back toward the point it opened from, then orders the window out and calls finish.
    /// A window that isn't shown finishes at once. A close while one runs is ignored; the first one finishes.
    public func dismiss(glass: CGRect, finish: @escaping @MainActor () -> Void) {
        guard !isClosing else { return }
        guard let window, window.isVisible, let layer = contentLayer(of: window) else {
            finish()
            return
        }
        isClosing = true
        generation += 1
        let generation = generation
        ignoredMouseBeforeClosing = window.ignoresMouseEvents
        window.ignoresMouseEvents = true
        holdShadow(of: window)
        if window.isKeyWindow {
            // A panel keeps the keyboard until it is ordered out. Ordering it straight back in, without making
            // it key, hands typing back to the app in front while the glass closes.
            window.orderOut(nil)
            window.orderFrontRegardless()
        }
        let duration = run(layer, to: startState(glass: glass, in: window, layer: layer), from: Self.settled, opening: false)
        // Holds the window, so it is ordered out even when its owner lets go of it first.
        schedule(duration) { [self, window] in
            guard self.generation == generation else { return }
            isClosing = false
            window.orderOut(nil)
            window.contentView?.layer.map(Self.removeMotion)
            window.ignoresMouseEvents = ignoredMouseBeforeClosing
            releaseShadow(of: window)
            finish()
        }
    }

    /// Gives the window a shadow or takes it away, once the glass settles if it is moving.
    public func setShadow(_ hasShadow: Bool) {
        if heldShadow == nil {
            window?.hasShadow = hasShadow
        } else {
            heldShadow = hasShadow
        }
    }

    private func holdShadow(of window: NSWindow) {
        heldShadow = heldShadow ?? window.hasShadow
        window.hasShadow = false
    }

    private func releaseShadow(of window: NSWindow) {
        window.hasShadow = heldShadow ?? window.hasShadow
        heldShadow = nil
    }

    private func contentLayer(of window: NSWindow) -> CALayer? {
        window.contentView?.wantsLayer = true
        return window.contentView?.layer
    }

    /// The layer drawn with its glass at the start of the morph, glass and origin given in screen coordinates.
    private func startState(glass: CGRect, in window: NSWindow, layer: CALayer) -> LayerState {
        let target = parentSpace(glass, in: window, layer: layer)
        let start = PanelMorph.settling(toward: origin.map { parentSpace($0, in: window, layer: layer) }, to: target)
        let transform = start.transform(from: target, about: layer.position)
        return (CATransform3DMakeAffineTransform(transform), Float(start.opacity))
    }

    /// A screen rect in the space around the layer, its superlayer's or the window's when it has none. Core Animation
    /// applies the transform there, about the layer's position.
    private func parentSpace(_ rect: CGRect, in window: NSWindow, layer: CALayer) -> CGRect {
        let inWindow = window.convertFromScreen(rect)
        return layer.convert(window.contentView?.convert(inWindow, from: nil) ?? inWindow, to: layer.superlayer)
    }

    /// Runs the layer to target from where a morph in flight has it, or else from fallback; returns how long.
    private func run(_ layer: CALayer, to target: LayerState, from fallback: LayerState, opening: Bool) -> TimeInterval {
        let inFlight = layer.animation(forKey: "panelMorph.opacity") == nil ? nil : layer.presentation()
        let from: LayerState = inFlight.map { ($0.transform, $0.opacity) } ?? fallback
        Self.removeMotion(from: layer)
        let reduced = reduceMotion()
        let fullDuration = opening ? PanelMorph.openDuration : PanelMorph.closeDuration
        let duration = reduced ? PanelMorph.reducedDuration : fullDuration
        var changes: [(String, Any, Any)] = [("opacity", from.opacity, target.opacity)]
        if !reduced {
            changes.append(("transform", NSValue(caTransform3D: from.transform), NSValue(caTransform3D: target.transform)))
        }
        for (keyPath, fromValue, toValue) in changes {
            let animation = CABasicAnimation(keyPath: keyPath)
            (animation.fromValue, animation.toValue, animation.duration) = (fromValue, toValue, duration)
            animation.timingFunction = ThawMotion.softLanding
            // Closing holds its end until the window is ordered out; opening ends on the layer's own, settled state.
            animation.fillMode = opening ? .removed : .forwards
            animation.isRemovedOnCompletion = opening
            layer.add(animation, forKey: "panelMorph." + keyPath)
        }
        return duration
    }

    private static func removeMotion(from layer: CALayer) {
        ["opacity", "transform"].forEach { layer.removeAnimation(forKey: "panelMorph." + $0) }
    }
}
