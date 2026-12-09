//
//  HoverWashLabel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

extension View {
    /// A plain button's text label, padded into the rounded wash it shows under the pointer.
    /// Offset the button by -ThawSpacing.tight horizontally to keep the text on a row's edge.
    func hoverWashLabel() -> some View {
        let shape = RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous)
        return padding(.horizontal, ThawSpacing.tight)
            .padding(.vertical, ThawSpacing.hairline)
            .contentShape(shape)
            .thawRowHover(in: shape)
    }

    /// A plain button's glyph, padded into the circle it shows under the pointer.
    func hoverWashIcon() -> some View {
        padding(ThawSpacing.tight)
            .contentShape(Circle())
            .thawRowHover(in: Circle())
    }
}
