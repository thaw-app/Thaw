//
//  ThawBarChrome.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// Isolate color-driven foreground and background so sample ticks do not rebuild the item grid.
/// The bar clips the result to its shape.
struct ThawBarChrome<Content: View>: View {
    let colorManager: ThawBarColorManager
    let menuBarManager: MenuBarManager
    let screen: NSScreen
    let appearance: ResolvedThawBarAppearance
    let overridesMenuBar: Bool
    let shape: ThawBarBorderShape
    @ViewBuilder let content: Content

    var body: some View {
        let sample = ThawBarColorManager.backgroundSample(
            for: screen.displayID,
            overridesMenuBar: overridesMenuBar,
            sharedSamples: menuBarManager.averageColors,
            localSample: colorManager.colorDisplayID == screen.displayID ? colorManager.colorInfo : nil
        ) ?? colorManager.lastSample(for: screen.displayID)
        content
            .foregroundStyle(ThawBarAppearanceForeground.resolve(
                appearance: appearance,
                sampledInfo: sample,
                adaptiveInfo: menuBarManager.averageColors[screen.displayID],
                palette: menuBarManager.wallpaperPalettes[screen.displayID],
                screen: screen
            ))
            .background {
                ThawBarAppearanceBackground(
                    appearance: appearance,
                    sampledColor: sample?.color,
                    adaptiveColor: menuBarManager.averageColors[screen.displayID]?.color,
                    palette: menuBarManager.wallpaperPalettes[screen.displayID],
                    shape: shape
                )
            }
            // The panel's shadow follows the bar's alpha, which a fill change alters too.
            // The bar itself switches the shadow on and off.
            .onChange(of: appearance, initial: true) {
                menuBarManager.thawBarPanelIfCreated?.invalidateShadow()
                menuBarManager.thawBarPanelIfCreated?.folderBar?.invalidateShadow()
            }
    }
}
