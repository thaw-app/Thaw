//
//  ControlItemImage.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa

// MARK: - ControlItemImage

/// Resolves references lazily to keep settings small and follow system appearance; only data stores pixels.
/// - Important: Case names and unlabeled payloads encode the chosen icon; renaming either silently discards it on launch.
nonisolated enum ControlItemImage: Codable, Hashable {
    /// An image produced by drawing code in the app.
    case builtin(_ name: ImageBuiltinName)
    /// A system symbol image.
    case symbol(_ name: String)
    /// An image in an asset catalog.
    case catalog(_ name: String)
    /// An image stored as data.
    case data(_ data: Data)

    /// A landscape bounding box preserves wide icons rather than squeezing them into a square.
    static let maximumSize = CGSize(width: 25, height: 17)

    /// Resolves this image for display.
    @MainActor
    func nsImage(for appState: AppState) -> NSImage? {
        switch self {
        case let .builtin(name):
            switch name {
            case .chevronLarge: Drawn.Chevron.large
            case .chevronSmall: Drawn.Chevron.small
            case .dividerLine: DividerMark.line
            case .dividerDot: DividerMark.dot
            case .dividerSlash: DividerMark.slash
            }
        case let .symbol(name):
            NSImage(systemSymbolName: name, accessibilityDescription: nil)
                .map { image in
                    image.isTemplate = true
                    return image
                }
        case let .catalog(name):
            // Catalog art is authored at its own scale, so it is brought down
            // to the menu bar rather than trusted to fit.
            NSImage(named: name).flatMap(Self.scaledToFitMenuBar)
        case let .data(data):
            NSImage(data: data)
                .map { image in
                    // Tint custom images only when explicitly marked as templates, or photos become solid blocks.
                    image.isTemplate = appState.settings.customThawIconIsTemplate
                    return image
                }
        }
    }

    /// A Custom section divider's image, fitted to the menu bar like a custom Thaw icon.
    @MainActor
    static func dividerImage(for mark: SectionDividerCustomMark) -> NSImage? {
        guard let image = NSImage(data: mark.data).flatMap(scaledToFitMenuBar) else { return nil }
        image.isTemplate = mark.isTemplate
        return image
    }

    /// Fits proportionally using the larger ratio so only the constraining dimension reaches maximumSize.
    @MainActor
    static func scaledToFitMenuBar(_ image: NSImage) -> NSImage? {
        let ratio = max(
            image.size.width / maximumSize.width,
            image.size.height / maximumSize.height
        )
        let fittedSize = CGSize(
            width: image.size.width / ratio,
            height: image.size.height / ratio
        )
        return image.resized(to: fittedSize)
    }
}

// MARK: - Badge dot

extension ControlItemImage {
    /// image, with the badge dot when showsDot.
    static func badged(_ image: NSImage?, showsDot: Bool) -> NSImage? {
        showsDot ? image.map(withBadgeDot) : image
    }

    /// image with a dot in its top-trailing corner and a clear ring cut around it, so the dot reads apart
    /// from the icon. A template icon gets a template dot for the menu bar to ink; a colour icon a red one.
    static func withBadgeDot(_ image: NSImage) -> NSImage {
        let size = image.size
        let diameter = (min(size.width, size.height) * 0.4).rounded()
        let dot = CGRect(x: size.width - diameter, y: size.height - diameter, width: diameter, height: diameter)
        let isTemplate = image.isTemplate
        let badged = NSImage(size: size, flipped: false) { bounds in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            // The layer keeps the clear ring inside this image, not the button drawn beneath it.
            context.beginTransparencyLayer(auxiliaryInfo: nil)
            image.draw(in: bounds)
            context.setBlendMode(.clear)
            context.fillEllipse(in: dot.insetBy(dx: -1.5, dy: -1.5))
            context.setBlendMode(.normal)
            context.setFillColor(isTemplate ? NSColor.black.cgColor : NSColor.systemRed.cgColor)
            context.fillEllipse(in: dot)
            context.endTransparencyLayer()
            return true
        }
        badged.isTemplate = isTemplate
        return badged
    }
}

// MARK: - ControlItemImage.ImageBuiltinName

nonisolated extension ControlItemImage {
    /// Names an image that the app draws for itself.
    ///
    /// - Important: These names are part of the encoded representation of a
    ///   ControlItemImage.
    enum ImageBuiltinName: Codable, Hashable {
        case chevronLarge
        case chevronSmall
        case dividerLine
        case dividerDot
        case dividerSlash
    }
}

// MARK: - Drawn images

extension ControlItemImage {
    /// Stored statics draw once per launch, not on each appearance update.
    private enum Drawn {
        enum Chevron {
            static let large = stroked(size: CGSize(width: 12, height: 12), lineWidth: 2)

            static let small = stroked(size: CGSize(width: 9, height: 9), lineWidth: 2)

            /// Half-line-width insets prevent stroke clipping; black template strokes let AppKit recolor for menu bar appearance.
            private static func stroked(size: CGSize, lineWidth: CGFloat) -> NSImage {
                let image = NSImage(size: size, flipped: false) { bounds in
                    let insetBounds = bounds.insetBy(dx: lineWidth / 2, dy: lineWidth / 2)
                    let trailingX = (insetBounds.midX + insetBounds.maxX) / 2
                    let leadingX = (insetBounds.minX + insetBounds.midX) / 2

                    let path = NSBezierPath()
                    path.move(to: CGPoint(x: trailingX, y: insetBounds.maxY))
                    path.line(to: CGPoint(x: leadingX, y: insetBounds.midY))
                    path.line(to: CGPoint(x: trailingX, y: insetBounds.minY))
                    path.lineWidth = lineWidth
                    path.lineCapStyle = .butt

                    NSColor.black.setStroke()
                    path.stroke()
                    return true
                }
                image.isTemplate = true
                return image
            }
        }
    }
}

/// The other section divider marks, sized to sit beside the small chevron.
private enum DividerMark {
    static let line = template(size: CGSize(width: 4, height: 14)) { bounds in
        NSBezierPath(roundedRect: CGRect(x: bounds.midX - 0.75, y: bounds.minY, width: 1.5, height: bounds.height), xRadius: 0.75, yRadius: 0.75).fill()
    }

    static let dot = template(size: CGSize(width: 9, height: 9)) { bounds in
        NSBezierPath(ovalIn: CGRect(x: bounds.midX - 2.5, y: bounds.midY - 2.5, width: 5, height: 5)).fill()
    }

    static let slash = template(size: CGSize(width: 8, height: 12)) { bounds in
        let path = NSBezierPath()
        path.move(to: CGPoint(x: bounds.minX + 1, y: bounds.minY + 1))
        path.line(to: CGPoint(x: bounds.maxX - 1, y: bounds.maxY - 1))
        path.lineWidth = 1.75
        path.lineCapStyle = .round
        path.stroke()
    }

    /// Black template drawing, so AppKit recolors it for the menu bar's appearance.
    private static func template(size: CGSize, draw: @escaping (CGRect) -> Void) -> NSImage {
        let image = NSImage(size: size, flipped: false) { bounds in
            NSColor.black.setFill()
            NSColor.black.setStroke()
            draw(bounds)
            return true
        }
        image.isTemplate = true
        return image
    }
}
