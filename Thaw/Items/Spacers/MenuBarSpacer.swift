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
    /// More than fits in the widest spacer.
    static let maxTextLength = 80

    let id: UUID
    var width: CGFloat
    /// Fills an empty spacer, or inks its mark; nil leaves the gap clear and draws a mark in the menu bar's ink.
    var color: ThawColor?
    var mark: Mark
    /// Shown while the mark is text, and kept when another mark is chosen.
    var text: String

    init(id: UUID = UUID(), width: CGFloat = Self.defaultWidth, color: ThawColor? = nil, mark: Mark = .empty, text: String = "") {
        self.id = id
        self.width = width.clamped(to: Self.minWidth ... Self.maxWidth)
        self.color = color
        self.mark = mark
        self.text = text
    }

    private enum CodingKeys: String, CodingKey {
        case id, width, color, mark, text
    }

    /// Spacers saved before marks or their text existed come back without them.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        width = try container.decode(CGFloat.self, forKey: .width)
        color = try container.decodeIfPresent(ThawColor.self, forKey: .color)
        mark = try container.decodeIfPresent(Mark.self, forKey: .mark) ?? .empty
        text = try container.decodeIfPresent(String.self, forKey: .text) ?? ""
    }
}

extension MenuBarSpacer {
    /// What a spacer shows in its gap: the section dividers' line, dot or slash, a symbol, or the spacer's own text.
    nonisolated enum Mark: String, CaseIterable, Codable, Identifiable {
        case empty, line, dot, slash, star, diamond, heart, text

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
            case .text: "Text"
            }
        }

        /// The SF Symbol behind a symbol mark.
        var symbolName: String? {
            switch self {
            case .star: "star.fill"
            case .diamond: "diamond.fill"
            case .heart: "heart.fill"
            case .empty, .line, .dot, .slash, .text: nil
            }
        }

        private var dividerShape: DividerShape? {
            switch self {
            case .line: .line
            case .dot: .dot
            case .slash: .slash
            case .empty, .star, .diamond, .heart, .text: nil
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
        if mark == .text {
            return textImage
        }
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

    /// The width in the menu bar. Text too long for the chosen width widens the spacer, up to the widest one.
    var drawnWidth: CGFloat {
        guard mark == .text, !text.isEmpty else { return width }
        let needed = ceil(attributedText(ink: .black).size().width) + 2 * Self.textInset
        return max(width, min(needed, Self.maxWidth))
    }

    private static let textInset: CGFloat = 2

    private var textImage: NSImage {
        let ink = Self.ink(of: color)
        // A template keeps only the shape, which would leave an emoji as a blob.
        let isTemplate = ink == nil && !text.contains(where: \.isColorEmoji)
        let string = attributedText(ink: ink ?? (isTemplate ? .black : .labelColor))
        let image = NSImage(size: NSSize(width: drawnWidth, height: 16), flipped: false) { rect in
            let height = string.size().height
            string.draw(
                with: NSRect(x: rect.minX + Self.textInset, y: rect.midY - height / 2, width: rect.width - 2 * Self.textInset, height: height),
                options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
            )
            return true
        }
        image.isTemplate = isTemplate
        // The label color follows the menu bar only when it is drawn again.
        image.cacheMode = isTemplate || ink != nil ? .default : .never
        return image
    }

    private func attributedText(ink: NSColor) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byTruncatingTail
        return NSAttributedString(string: text, attributes: [.font: NSFont.menuBarFont(ofSize: 0), .foregroundColor: ink, .paragraphStyle: style])
    }

    private static func ink(of color: ThawColor?) -> NSColor? {
        guard let color, color.cgColor.alpha > 0 else { return nil }
        return NSColor(cgColor: color.cgColor)
    }
}

private nonisolated extension Character {
    /// Digits count as emoji too, so a character on its own must be drawn as one, or carry a variation or a skin tone.
    var isColorEmoji: Bool {
        guard let first = unicodeScalars.first else { return false }
        return first.properties.isEmojiPresentation || (first.properties.isEmoji && unicodeScalars.contains { $0 == "\u{FE0F}" || $0.properties.isEmojiModifier })
    }
}
