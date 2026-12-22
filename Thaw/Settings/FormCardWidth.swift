//
//  FormCardWidth.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics

/// The width of a grouped form's cards, for views laid out beside them rather than inside them.
nonisolated enum FormCardWidth {
    /// The widest a grouped form draws its cards, measured on macOS 27.
    static let maximum: CGFloat = 704

    /// The form's inset on each side of a card in a narrow column.
    static let inset: CGFloat = 20

    /// How far a row's text sits in from its card's edges, measured on macOS 27.
    static let contentInset: CGFloat = 10

    /// A card's width in a column of the given width; uncapped, it fills the column less the insets.
    static func inColumn(_ width: CGFloat, capped: Bool = true) -> CGFloat {
        capped ? min(width - 2 * inset, maximum) : width - 2 * inset
    }
}
