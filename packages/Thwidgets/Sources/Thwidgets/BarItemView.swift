//
//  BarItemView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Draws an item in a layer. A new button image makes the system copy the whole item each time, which costs far more than the drawing.
@MainActor
final class BarItemView: NSView {
    private var image: NSImage?

    override var wantsUpdateLayer: Bool {
        true
    }

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.contentsGravity = .center
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    /// Clicks belong to the item's button.
    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }

    override func updateLayer() {
        guard let image, let layer else { return }
        let scale = window?.backingScaleFactor ?? 2
        let isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua, .vibrantLight, .vibrantDark]).map { $0 == .darkAqua || $0 == .vibrantDark } ?? false
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contentsScale = scale
        layer.contents = Self.picture(of: image, color: isDark ? .white : .black, scale: scale)
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsDisplay = true
    }

    /// A complete draw also renews the system's copies of the item. The others leave them as they were.
    func show(_ image: NSImage, isComplete: Bool) {
        self.image = image
        if isComplete || window == nil {
            needsDisplay = true
        } else {
            updateLayer()
        }
    }

    static func picture(of template: NSImage, color: NSColor, scale: CGFloat) -> CGImage? {
        let size = template.size
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil,
            width: Int((size.width * scale).rounded(.up)),
            height: Int((size.height * scale).rounded(.up)),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: space,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let bounds = NSRect(origin: .zero, size: size)
        template.draw(in: bounds)
        color.set()
        bounds.fill(using: .sourceIn)
        return context.makeImage()
    }
}
