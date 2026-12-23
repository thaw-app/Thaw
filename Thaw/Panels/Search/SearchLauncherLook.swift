//
//  SearchLauncherLook.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

@MainActor
extension AppState {
    /// The search panel's look for the menu bar's current appearance.
    var searchLauncherLook: LauncherLook {
        let configuration = appearanceManager.effectiveConfiguration
        return SharedAppearance(
            configuration: configuration.current,
            shapeKind: configuration.shapeKind,
            hasRoundedShape: configuration.hasRoundedShape,
            isDark: SystemAppearance.current == .dark
        ).launcherLook()
    }

    /// The search field's beam, from the same look.
    var searchFieldBeam: SearchFieldBeam {
        let configuration = appearanceManager.effectiveConfiguration
        return MenuBarBeamRule.searchFieldBeam(configuration.current.beam, shapeKind: configuration.shapeKind)
    }
}
