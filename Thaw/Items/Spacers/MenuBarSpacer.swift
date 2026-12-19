//
//  MenuBarSpacer.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import ThawUI

/// One user-created spacer item.
nonisolated struct MenuBarSpacer: Codable, Identifiable, Equatable {
    /// The narrowest useful spacer; anything below reads as a normal gap.
    static let minWidth: CGFloat = 8
    /// Wide enough to push items past a notch without being a footgun.
    static let maxWidth: CGFloat = 300
    /// A visible, obviously-intentional default gap.
    static let defaultWidth: CGFloat = 40

    let id: UUID
    var width: CGFloat
    /// Fills an empty spacer, or inks its mark; nil leaves the gap clear and draws a mark in the menu bar's ink.
    var color: ThawColor?
    var mark: Mark

    init(id: UUID = UUID(), width: CGFloat = Self.defaultWidth, color: ThawColor? = nil, mark: Mark = .empty) {
        self.id = id
        self.width = width.clamped(to: Self.minWidth ... Self.maxWidth)
        self.color = color
        self.mark = mark
    }

    private enum CodingKeys: String, CodingKey {
        case id, width, color, mark
    }

    /// Spacers saved before marks existed have no mark key and come back empty.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        width = try container.decode(CGFloat.self, forKey: .width)
        color = try container.decodeIfPresent(ThawColor.self, forKey: .color)
        mark = try container.decodeIfPresent(Mark.self, forKey: .mark) ?? .empty
    }
}

extension MenuBarSpacer {
    /// What a spacer shows in its gap: the section dividers' line, dot or slash, or a symbol.
    nonisolated enum Mark: String, CaseIterable, Codable, Identifiable {
        case empty, line, dot, slash, star, diamond, heart

        var id: Self {
            self
        }

        /// A mark from a newer Thaw reads as empty, so the other spacers still load.
        init(from decoder: any Decoder) throws {
            self = try Self(rawValue: decoder.singleValueContainer().decode(String.self)) ?? .empty
        }

        var title: LocalizedStringResource {
            switch self {
            case .empty: "None"
            case .line: "Line"
            case .dot: "Dot"
            case .slash: "Slash"
            case .star: "Star"
            case .diamond: "Diamond"
            case .heart: "Heart"
            }
        }

        /// The SF Symbol behind a symbol mark.
        var symbolName: String? {
            switch self {
            case .star: "star.fill"
            case .diamond: "diamond.fill"
            case .heart: "heart.fill"
            case .empty, .line, .dot, .slash: nil
            }
        }

        private var dividerShape: DividerShape? {
            switch self {
            case .line: .line
            case .dot: .dot
            case .slash: .slash
            case .empty, .star, .diamond, .heart: nil
            }
        }

        /// Draws the mark centered in rect, shrunk to fit when the spacer is narrower than it.
        func draw(in rect: NSRect, ink: NSColor) {
            if let dividerShape {
                ink.setFill()
                ink.setStroke()
                dividerShape.draw(in: Self.centered(dividerShape.size, in: rect))
                return
            }
            let configuration = NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)
                .applying(NSImage.SymbolConfiguration(paletteColors: [ink]))
            guard let symbolName,
                  let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?.withSymbolConfiguration(configuration)
            else { return }
            symbol.draw(in: Self.centered(symbol.size, in: rect))
        }

        private static func centered(_ size: NSSize, in rect: NSRect) -> NSRect {
            guard size.width > 0, size.height > 0 else { return .zero }
            let scale = min(1, rect.width / size.width, rect.height / size.height)
            let fitted = NSSize(width: size.width * scale, height: size.height * scale)
            return NSRect(x: rect.midX - fitted.width / 2, y: rect.midY - fitted.height / 2, width: fitted.width, height: fitted.height)
        }
    }

    /// The status item's picture: macOS 27 composites only buttons with an image, so an empty gap still gets one.
    /// A mark with no color, or a fully transparent one, is a template and takes the menu bar's ink.
    var image: NSImage {
        let (color, mark) = (color, mark)
        let image = NSImage(size: NSSize(width: width, height: 16), flipped: false) { rect in
            let ink = Self.ink(of: color)
            if mark != .empty {
                mark.draw(in: rect, ink: ink ?? .black)
            } else if let ink {
                ink.setFill()
                NSBezierPath(roundedRect: rect.insetBy(dx: 1, dy: 1), xRadius: 4, yRadius: 4).fill()
            }
            return true
        }
        image.isTemplate = mark != .empty && Self.ink(of: color) == nil
        return image
    }

    private static func ink(of color: ThawColor?) -> NSColor? {
        guard let color, color.cgColor.alpha > 0 else { return nil }
        return NSColor(cgColor: color.cgColor)
    }
}
