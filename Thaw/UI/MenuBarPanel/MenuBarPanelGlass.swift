//
//  MenuBarPanelGlass.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

extension View {
    /// The panel's glass: the regular glass Punkto's panel window draws, so a sheet or a sidebar card looks as Punkto
    /// does. It follows light and dark and the Liquid Glass setting.
    func panelGlass(in shape: some InsettableShape) -> some View {
        clipShape(shape)
            .thawGlass(.panel, in: shape)
    }
}
