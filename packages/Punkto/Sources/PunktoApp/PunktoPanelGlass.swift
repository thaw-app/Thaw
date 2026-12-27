//
//  PunktoPanelGlass.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// The settings row that turns the panel's glass off. The open panel changes at once.
struct PunktoGlassRow: View {
    @AppStorage(PunktoSettings.usesGlassKey) private var usesGlass = true

    var body: some View {
        PanelSwitchRow(
            title: Text("Liquid Glass", bundle: .module),
            subtitle: Text("Turn this off for a solid panel that your wallpaper and windows don't show through.", bundle: .module),
            isOn: $usesGlass
        ) {
            PanelIcon(systemName: "square.on.square", isActive: usesGlass)
        }
    }
}

/// Hands the saved choice to every panelGlass in the panel: the sheet under the item, or the sidebar's cards and bar.
struct PunktoGlassChoice: ViewModifier {
    @AppStorage(PunktoSettings.usesGlassKey) private var usesGlass = true

    func body(content: Content) -> some View {
        content.environment(\.panelUsesGlass, usesGlass)
    }
}

/// The Punkto Bar's backdrop: Thaw's default material, or solid with the glass off.
struct PunktoBarSurface<S: Shape>: ViewModifier {
    let shape: S
    @AppStorage(PunktoSettings.usesGlassKey) private var usesGlass = true

    func body(content: Content) -> some View {
        content.background(
            usesGlass ? AnyShapeStyle(.regularMaterial) : AnyShapeStyle(Color(nsColor: .windowBackgroundColor)),
            in: shape
        )
    }
}

#if DEBUG
    #Preview("Solid panel") {
        PunktoPanel(model: .preview())
            .defaultAppStorage(PunktoSettings.solidPreviewStore)
    }

    private extension PunktoSettings {
        /// A throwaway suite with the glass off, so the preview leaves the real setting alone.
        static var solidPreviewStore: UserDefaults {
            let domain = "org.thaw.punkto.solid-preview"
            guard let store = UserDefaults(suiteName: domain) else {
                preconditionFailure("Could not create the preview preferences")
            }
            store.removePersistentDomain(forName: domain)
            store.set(false, forKey: usesGlassKey)
            return store
        }
    }
#endif
