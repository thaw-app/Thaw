//
//  MenuBarLiquidGlassContainerView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa

private final class MenuBarLiquidGlassFadeView: NSView {
    var isEnabled = false {
        didSet {
            needsDisplay = oldValue != isEnabled
        }
    }

    override var isFlipped: Bool {
        true
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isEnabled,
              let context = NSGraphicsContext.current?.cgContext,
              let gradient = CGGradient(
                  colorsSpace: CGColorSpace(name: CGColorSpace.displayP3),
                  // Keep the upper third dense for legible titles on bright wallpaper; reveal glass through the lower half.
                  colors: [
                      NSColor.black.withAlphaComponent(0.96).cgColor,
                      NSColor.black.withAlphaComponent(0.88).cgColor,
                      NSColor.black.withAlphaComponent(0.42).cgColor,
                      NSColor.clear.cgColor,
                  ] as CFArray,
                  locations: [0, 0.3, 0.62, 1]
              )
        else { return }

        context.drawLinearGradient(
            gradient,
            start: CGPoint(x: bounds.midX, y: bounds.minY),
            end: CGPoint(x: bounds.midX, y: bounds.maxY),
            options: []
        )
    }
}

final class MenuBarLiquidGlassContainerView: NSView {
    private var glassViews = [NSGlassEffectView]()
    private let fadeView = MenuBarLiquidGlassFadeView()
    private let maskLayer = CAShapeLayer()
    private let borderLayer = CAShapeLayer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.mask = maskLayer
        fadeView.autoresizingMask = [.width, .height]
        addSubview(fadeView)
        borderLayer.fillColor = nil
        borderLayer.zPosition = 1
        layer?.addSublayer(borderLayer)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(
        path: CGPath,
        tint: Tint,
        effectOpacity: Double,
        usesDarkFade: Bool,
        border: Border,
        cornerRadius: CGFloat? = nil
    ) {
        let componentBounds = MenuBarLiquidGlassGeometry.componentBounds(of: path)
        while glassViews.count < componentBounds.count {
            let glassView = NSGlassEffectView()
            glassView.style = .clear
            addSubview(glassView, positioned: .below, relativeTo: fadeView)
            glassViews.append(glassView)
        }

        for (index, glassView) in glassViews.enumerated() {
            guard index < componentBounds.count else {
                glassView.isHidden = true
                continue
            }
            let componentBounds = componentBounds[index]
            glassView.frame = componentBounds
            glassView.cornerRadius = MenuBarLiquidGlassGeometry.glassCornerRadius(
                for: componentBounds, pathCornerRadius: cornerRadius
            )
            glassView.alphaValue = effectOpacity
            glassView.tintColor = tint.isColored
                ? NSColor(cgColor: tint.color)?.withAlphaComponent(tint.opacity)
                : nil
            glassView.isHidden = false
        }

        fadeView.frame = bounds
        fadeView.isEnabled = usesDarkFade
        maskLayer.frame = bounds
        maskLayer.path = path
        borderLayer.frame = bounds
        borderLayer.path = path
        borderLayer.strokeColor = border.color
        borderLayer.lineWidth = border.width * 2
        borderLayer.lineDashPattern = border.style.dashPattern(width: border.width)?.map { NSNumber(value: Double($0)) }
        borderLayer.isHidden = border.color == nil
    }

    override func hitTest(_: NSPoint) -> NSView? {
        nil
    }
}

extension MenuBarLiquidGlassContainerView {
    /// The color laid over the glass, used only when isColored is set.
    struct Tint {
        var isColored: Bool
        var color: CGColor
        var opacity: Double
    }

    /// The stroke drawn along the shape; a nil color draws none.
    struct Border {
        static let none = Border(color: nil, width: 0)

        var color: CGColor?
        var width: Double
        var style: MenuBarBorderStyle = .solid
    }
}
