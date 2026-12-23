//
//  SettingsPopoverText.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// A short explanation in a popover.
struct SettingsPopoverText: View {
    let text: LocalizedStringResource
    let width: CGFloat

    var body: some View {
        Text(text)
            .font(ThawType.body)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: width, alignment: .leading)
            .padding(ThawSpacing.gutter)
    }
}
