//
//  PunktoPanelWindow.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// The glass window the panel shows in, shaped like a Control Center panel. It takes clicks and
/// keys without making Punkto the active app.
final class PunktoPanelWindow: NSPanel {
    private static let cornerRadius: CGFloat = 16
    /// Between the menu bar and the panel's top edge.
    private static let gap: CGFloat = 6
    /// Keeps the panel off the screen's edges.
    private static let screenMargin: CGFloat = 8

    /// Where the top edge stays while the content grows or shrinks.
    private var anchor: (top: CGFloat, left: CGFloat, screen: NSRect)?

    init(content: NSView) {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: true
        )
        // isFloatingPanel sets its own level, so the level comes after it.
        isFloatingPanel = true
        level = .popUpMenu
        hidesOnDeactivate = false
        // The controller owns the panel and drops it on close.
        isReleasedWhenClosed = false
        isMovable = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]

        contentView = Self.glass(around: content, cornerRadius: Self.cornerRadius)
    }

    /// Glass behind content, clipped to rounded corners. The access guide uses it too.
    static func glass(around content: NSView, cornerRadius: CGFloat) -> NSView {
        let glass = NSGlassEffectView()
        glass.cornerRadius = cornerRadius
        glass.contentView = content
        glass.autoresizingMask = [.width, .height]
        // The glass view's square bounds otherwise show past its rounded corners as dark edges,
        // so a container clips everything to the panel's shape.
        let shape = NSView()
        shape.wantsLayer = true
        shape.layer?.cornerRadius = cornerRadius
        shape.layer?.cornerCurve = .continuous
        shape.layer?.masksToBounds = true
        shape.addSubview(glass)
        return shape
    }

    override var canBecomeKey: Bool {
        true
    }

    /// The height a panel can take under an item whose bottom edge is at `itemBottom`, leaving the screen margin.
    static func room(under itemBottom: CGFloat, in visibleFrame: NSRect) -> CGFloat {
        itemBottom - gap - visibleFrame.minY - screenMargin
    }

    /// Opens the panel under the status item, whose frame is in screen coordinates.
    func show(under itemFrame: NSRect, on screen: NSScreen, size: NSSize) {
        anchor = (itemFrame.minY - Self.gap, itemFrame.minX, screen.visibleFrame)
        fit(size)
        PunktoPanelEntrance.present(self)
        makeKey()
        // The shadow follows the drawn shape only once the content has drawn.
        DispatchQueue.main.async { [weak self] in
            self?.invalidateShadow()
        }
    }

    /// Resizes to the content, keeping the top edge in place and the panel on screen.
    func fit(_ size: NSSize) {
        guard let anchor, size.width > 0, size.height > 0 else { return }
        let left = min(
            max(anchor.left, anchor.screen.minX + Self.screenMargin),
            anchor.screen.maxX - Self.screenMargin - size.width
        )
        setFrame(NSRect(x: left, y: anchor.top - size.height, width: size.width, height: size.height), display: true)
        contentView?.subviews.first?.frame = contentView?.bounds ?? .zero
        invalidateShadow()
    }
}
