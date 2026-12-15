//
//  HoldToPreviewButton.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Holding previews the inactive appearance mode on the real menu bar.
struct HoldToPreviewButton: View {
    @Environment(AppState.self) private var appState

    let previewedAppearance: SystemAppearance

    var body: some View {
        Button("Hold to Preview") {
            // Intentionally empty: pressing, not clicking, drives the preview.
        }
        .buttonStyle(
            PressReportingButtonStyle { isPressed in
                let manager = appState.appearanceManager
                manager.showPreview(isPressed ? previewConfiguration(of: manager) : nil)
            }
        )
    }

    private func previewConfiguration(of manager: MenuBarAppearanceManager) -> MenuBarAppearancePartialConfiguration {
        switch previewedAppearance {
        case .light: manager.editedConfiguration.lightModeConfiguration
        case .dark: manager.editedConfiguration.darkModeConfiguration
        }
    }
}

/// Reports press and release to drive continuous previews rather than one-shot actions.
private struct PressReportingButtonStyle: ButtonStyle {
    let onPressChange: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, ThawSpacing.row)
            .padding(.vertical, ThawSpacing.capsuleInset)
            .thawGlass(.control, in: Capsule(style: .continuous))
            .opacity(configuration.isPressed ? 0.7 : 1.0)
            .onChange(of: configuration.isPressed) { _, isPressed in
                onPressChange(isPressed)
            }
    }
}
