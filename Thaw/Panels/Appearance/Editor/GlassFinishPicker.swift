//
//  GlassFinishPicker.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The glass Effect menu, with plain glass under Glass and the other finishes
/// under Liquid Glass, followed by the Tint switch while plain glass is chosen.
struct GlassFinishPicker: View {
    @Binding var style: MenuBarGlassStyle
    @Binding var isTinted: Bool

    var body: some View {
        LabeledContent("Effect") {
            ThawPicker("Glass Style", selection: $style) {
                Section("Glass") {
                    ForEach(MenuBarGlassStyle.glassFinishes, id: \.self) { style in
                        Text(style.localized).tag(style)
                    }
                }
                Section("Liquid Glass") {
                    ForEach(MenuBarGlassStyle.liquidGlassFinishes, id: \.self) { style in
                        Text(style.localized).tag(style)
                    }
                }
            }
            .labelsHidden()
        }
        // Dynamic Glass always takes a tint and the finishes built on private settings never do.
        if style == .regular {
            Toggle("Tint", isOn: $isTinted)
                .help("Makes the glass lighter so a tint color can show through.")
        }
    }
}
