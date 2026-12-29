//
//  ThawBarItemLabel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI

/// The size of the names under the Thaw Bar's items, which follows the item size.
public nonisolated struct ThawBarItemLabel: Equatable, Sendable {
    static let sidePadding: CGFloat = 4
    private static let bottomPadding: CGFloat = 3
    /// An icon's height and a little air. A picture is as tall as the menu bar, mostly empty above and
    /// below, and a name under all of it would sit far from what it names.
    private static let glyphHeight: CGFloat = 28

    public let fontSize: CGFloat
    private let scale: CGFloat

    public init(scale: CGFloat) {
        self.scale = scale
        fontSize = (10 * scale).clamped(to: 9 ... 16)
    }

    private var font: NSFont {
        .systemFont(ofSize: fontSize)
    }

    /// The height the name takes under the item, with the space below it.
    public var height: CGFloat {
        (font.ascender - font.descender + font.leading).rounded(.up) + Self.bottomPadding
    }

    /// The height kept for the picture above the name.
    func glyphHeight(inRow rowHeight: CGFloat) -> CGFloat {
        min(rowHeight, (Self.glyphHeight * scale).rounded())
    }

    /// One item's height with its name.
    public func itemHeight(inRow rowHeight: CGFloat) -> CGFloat {
        glyphHeight(inRow: rowHeight) + height
    }

    /// The width the name takes with the space at its sides. A longer name is cut off at the end.
    public func width(of name: String) -> CGFloat {
        let text = NSAttributedString(string: name, attributes: [.font: font]).size().width
        return min((text + 1).rounded(.up), (fontSize * 8).rounded()) + Self.sidePadding * 2
    }
}

/// An item's picture with its name centered under it.
public struct ThawBarLabeledItem<Glyph: View>: View {
    private let name: String
    private let label: ThawBarItemLabel
    private let glyphWidth: CGFloat
    private let rowHeight: CGFloat
    private let glyph: Glyph

    public init(
        name: String,
        label: ThawBarItemLabel,
        glyphWidth: CGFloat,
        rowHeight: CGFloat,
        @ViewBuilder glyph: () -> Glyph
    ) {
        self.name = name
        self.label = label
        self.glyphWidth = glyphWidth
        self.rowHeight = rowHeight
        self.glyph = glyph()
    }

    public var body: some View {
        let nameWidth = label.width(of: name)
        VStack(spacing: 0) {
            glyph
                .frame(height: label.glyphHeight(inRow: rowHeight))
            Text(verbatim: name)
                .font(.system(size: label.fontSize))
                .lineLimit(1)
                .truncationMode(.tail)
                .padding(.horizontal, ThawBarItemLabel.sidePadding)
                .frame(width: nameWidth, height: label.height, alignment: .top)
                // The item already reads its name.
                .accessibilityHidden(true)
        }
        .frame(width: max(glyphWidth, nameWidth))
    }
}

extension ThawBarItemView {
    /// The item's picture, with its name under it when the bar shows names, or beside it in the list.
    @ViewBuilder
    func face(_ image: MenuBarItemDisplayImage, badge: String?) -> some View {
        let size = sizing.glyphSize(for: image)
        // Colour icons keep their colours. Single-ink captures take this bar's ink, since the menu bar they
        // were cropped from can be the opposite brightness.
        let glyph = MenuBarItemGlyph(
            image: image,
            fittingHeight: sizing.fittingHeight,
            reinksCaptures: true,
            trimsCapturePadding: sizing.trimsCapturePadding,
            drawnSize: size
        )
        if let listStyle {
            ThawBarListRow(
                name: source.name(for: entry),
                columns: listStyle.columns,
                metrics: listStyle.metrics,
                height: listStyle.height,
                pictureWidth: size.width,
                appIcon: listStyle.metrics.isReading(width: size.width) ? source.appIcon(for: entry) : nil
            ) {
                glyph.scaleEffect(glyphScale)
            } badge: {
                // Rows meet, and the bar cuts off what sticks out of the first one.
                badgeView(badge).offset(y: 6)
            }
        } else if let label {
            ThawBarLabeledItem(name: source.name(for: entry), label: label, glyphWidth: size.width, rowHeight: glyphRowHeight) {
                glyph
                    .scaleEffect(glyphScale)
                    .frame(maxHeight: label.glyphHeight(inRow: glyphRowHeight))
                    .overlay(alignment: .topTrailing) { badgeView(badge) }
            }
        } else {
            glyph
        }
    }

    @ViewBuilder
    func badgeView(_ badge: String?) -> some View {
        if let badge {
            ThawBarItemBadge(label: badge)
                .offset(x: 4, y: -4)
        }
    }
}
