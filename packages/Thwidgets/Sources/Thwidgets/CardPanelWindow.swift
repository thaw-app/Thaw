//
//  CardPanelWindow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

/// The panel below the menu bar. It never becomes the key window, so typing goes on where it was.
@MainActor
final class CardPanelWindow {
    var onPointer: ((_ isOver: Bool) -> Void)?

    private static let gap: CGFloat = 4
    private static let margin: CGFloat = 8
    private static let fade: TimeInterval = 0.15

    /// Made for the first card and released with the last, so a panel that isn't open takes no memory.
    private var panel: NSPanel?

    /// Without an item to be seen it opens where the menu bar ends.
    func show(_ content: some View, below item: NSRect?, takesPointer: Bool) {
        let isNew = panel == nil
        let panel = panel ?? Self.makePanel()
        self.panel = panel
        let backdrop = PanelBackdrop { [weak self] in self?.onPointer?($0) }
        let screen = item.flatMap { item in NSScreen.screens.first { $0.frame.intersects(item) } } ?? NSScreen.screens.first
        let place = { [weak panel] (size: CGSize) in
            guard let panel, let screen else { return }
            panel.setFrame(NSRect(origin: Self.origin(of: size, below: item, in: screen.visibleFrame), size: size), display: true)
        }
        // The content grows as the rest of it is found, and the panel with it.
        let hosting = FirstClickHostingView(rootView: content.fixedSize()
            .onGeometryChange(for: CGSize.self, of: \.size) { place($0) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top))
        hosting.sizingOptions = []
        hosting.frame = backdrop.bounds
        hosting.autoresizingMask = [.width, .height]
        backdrop.addSubview(hosting)
        panel.contentView = backdrop
        panel.ignoresMouseEvents = !takesPointer
        place(NSHostingController(rootView: content).sizeThatFits(in: CGSize(width: CGFloat.infinity, height: .infinity)))
        panel.alphaValue = isNew && !Self.reducesMotion ? 0 : 1
        panel.orderFrontRegardless()
        animate(panel, to: 1)
    }

    func hide() {
        guard let panel else { return }
        self.panel = nil
        panel.ignoresMouseEvents = true
        guard !Self.reducesMotion else {
            panel.orderOut(nil)
            return
        }
        animate(panel, to: 0) { panel.orderOut(nil) }
    }

    private func animate(_ panel: NSPanel, to alpha: CGFloat, completion: (@MainActor () -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.reducesMotion ? 0 : Self.fade
            panel.animator().alphaValue = alpha
        } completionHandler: {
            MainActor.assumeIsolated { completion?() }
        }
    }

    /// Centered below the item, but never past the edge of the screen.
    static func origin(of size: CGSize, below item: NSRect?, in visible: NSRect) -> NSPoint {
        let right = visible.maxX - size.width - margin
        let top = min(item?.minY ?? visible.maxY, visible.maxY)
        let x = item.map { min(max($0.midX - size.width / 2, visible.minX + margin), right) } ?? right
        return NSPoint(x: x.rounded(), y: (top - gap - size.height).rounded())
    }

    private static var reducesMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private static func makePanel() -> NSPanel {
        let panel = QuietPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.animationBehavior = .none
        return panel
    }
}

private final class QuietPanel: NSPanel {
    override var canBecomeKey: Bool {
        false
    }

    override var canBecomeMain: Bool {
        false
    }
}

/// A panel that is never key would otherwise swallow the first click on a button.
private final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        true
    }
}

/// The menu's material, which also tells whether the pointer is over the panel.
private final class PanelBackdrop: NSVisualEffectView {
    private static let radius: CGFloat = 14
    private let onPointer: (Bool) -> Void

    init(onPointer: @escaping (Bool) -> Void) {
        self.onPointer = onPointer
        super.init(frame: .zero)
        material = .menu
        state = .active
        maskImage = Self.mask
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func mouseEntered(with _: NSEvent) {
        onPointer(true)
    }

    override func mouseExited(with _: NSEvent) {
        onPointer(false)
    }

    private static var mask: NSImage {
        let side = radius * 2 + 1
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }
}
