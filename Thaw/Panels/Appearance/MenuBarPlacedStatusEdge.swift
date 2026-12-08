//
//  MenuBarPlacedStatusEdge.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import Combine
import CoreGraphics
import MenuBarModel
import ThawAXCore

/// Tracks the actual right-hand status run, including system controls that Thaw cannot own.
@MainActor
final class MenuBarPlacedStatusEdge {
    private var poll: AnyCancellable?
    private var isReading = false
    private(set) var settledFrame: CGRect?
    private(set) var lastReadFrame: CGRect?
    private(set) var hasSeenInk = false

    private(set) var hasSample = false

    func follow(_ sample: @escaping @MainActor () async -> Void) {
        guard poll == nil else { return }
        poll = IdleGate.shared.repeating(every: 0.25, tolerance: 0.025, mode: .common) { [weak self] in
            guard let self, !isReading else { return }
            isReading = true
            await sample()
            isReading = false
        }
    }

    func accept(_ frame: CGRect?) -> Bool {
        guard let frame, frame != lastReadFrame else { return false }
        lastReadFrame = frame
        hasSeenInk = false
        hasSample = true
        settledFrame = frame
        return true
    }

    func frame(matching drawn: MenuBarGeometryRefresh.Snapshot?, notch: CGRect?) -> CGRect? {
        guard let drawn, drawn.hasInkBounds, let frame = lastReadFrame,
              let leadingX = MenuBarSplitPillGeometry.ItemSpans(drawn.itemBounds, notch: notch).trailing?.lowerBound
        else { return settledFrame }
        if (frame.minX ..< frame.maxX).contains(leadingX) {
            hasSeenInk = true
            settledFrame = frame
        } else if leadingX < frame.minX || (hasSeenInk && leadingX >= frame.maxX) {
            // AX can keep an old slot while the glyphs move or after their icon is gone.
            settledFrame = nil
        }
        return settledFrame
    }

    /// Slots from before a reflow must not overwrite the freshly drawn bar.
    func beginReflow() {
        lastReadFrame = nil
        hasSeenInk = false
        settledFrame = nil
    }

    func cancel() {
        poll = nil
        hasSample = false
        beginReflow()
    }

    static func read(on panel: MenuBarOverlayPanel?) async -> CGRect? {
        guard let panel, panel.isVisible, panel.alphaValue > 0 else { return nil }
        let screen = panel.owningScreen
        return await read(displayID: screen.displayID, notch: screen.frameOfNotch)
    }

    @concurrent
    private nonisolated static func read(displayID: CGDirectDisplayID, notch: CGRect?) async -> CGRect? {
        let screen = CGDisplayBounds(displayID)
        guard let bar = AXPrimitives.menuBarAgentWindowEntries(onDisplay: screen, messagingTimeout: 0.05) else { return nil }
        return leadingSlot(in: bar, on: screen, ownPID: getpid(), notch: notch)
    }

    nonisolated static func leadingSlot(
        in bar: [MenuBarAgentWindow.Entry], on screen: CGRect, ownPID: pid_t, notch: CGRect?
    ) -> CGRect? {
        var leading: CGRect?
        let complete = visitPlacedFrames(in: bar, on: screen, ownPID: ownPID) { frame in
            if let notch, frame.maxX <= notch.maxX || MenuBarSplitPillGeometry.ItemSpans.isOverflow(frame, notch: notch) {
                return
            }
            if frame.minX < (leading?.minX ?? screen.maxX) { leading = frame }
        }
        return complete ? leading : nil
    }

    nonisolated static func visitPlacedFrames(
        in bar: [MenuBarAgentWindow.Entry], on screen: CGRect, ownPID: pid_t, _ visit: (CGRect) -> Void
    ) -> Bool {
        for entry in bar {
            let frame = entry.frame
            if frame.isEmpty {
                guard entry.isDepartingPlaceholder else { return false }
            } else if !(entry.ownerPID == ownPID && frame.width <= 1),
                      MenuBarItemGeometry.barScreen(holding: frame, among: [screen]) != nil
            {
                visit(frame)
            }
        }
        return true
    }
}
