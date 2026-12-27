//
//  FocusStandInNotice.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// Under the Full hiding method macOS 27 hides Focus while any item is hidden. When Control Center is set
/// to show it and Thaw isn't standing in for it, Layout says so and offers the stand-in.
struct FocusStandInNotice: View {
    @Bindable var settings: LayoutSettings
    /// Read by the caller, so tests don't depend on this Mac's Control Center settings.
    let focusShownInControlCenter: Bool

    var body: some View {
        if Self.shows(
            focusShownInControlCenter: focusShownInControlCenter,
            focusReplaced: settings.controlCenterReplacements.isReplaced(.focus),
            method: HidingMethod(nativeAppHidingEnabled: settings.enableNativeAppHiding)
        ) {
            SettingsWarningPill(
                title: "Focus is hidden",
                message: "macOS hides Focus while items are hidden. \(Constants.displayName) can show its own Focus icon instead.",
                systemImage: "moon.fill",
                tint: .orange,
                actionTitle: "Show Focus",
                action: { Self.replaceFocus(in: &settings.controlCenterReplacements) }
            )
        }
    }

    /// The Native method leaves Apple's items on the bar, so Focus is only hidden under Full.
    static func shows(focusShownInControlCenter: Bool, focusReplaced: Bool, method: HidingMethod) -> Bool {
        method.hidesAppleItems && focusShownInControlCenter && !focusReplaced
    }

    /// Replaces Focus alone; the other modules stay as they were.
    static func replaceFocus(in replacements: inout ControlCenterReplacements) {
        replacements.setReplaced(.focus, true)
    }

    /// Whether Control Center is set to show Focus in the menu bar.
    /// isShownInMenuBar reads this Mac's Control Center settings; tests pass their own.
    static func focusShownInControlCenter(
        isShownInMenuBar: @MainActor (String) -> Bool = SystemExtraTakeoverCoordinator.isShownInMenuBar
    ) -> Bool {
        isShownInMenuBar(MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.focusmode").tagIdentifier)
    }
}

#if DEBUG
    /// The notice shows only under Full hiding with Focus shown in Control Center and not yet replaced.
    /// Its settings have no app behind them, so Show Focus changes only the preview's preferences.
    #Preview("Focus is hidden") {
        let domain = "com.stonerl.Thaw.focus-notice-preview"
        guard let store = UserDefaults(suiteName: domain) else {
            preconditionFailure("Could not create the preview preferences")
        }
        store.removePersistentDomain(forName: domain)
        Defaults.store = store
        let settings = LayoutSettings()
        settings.enableNativeAppHiding = false
        return FocusStandInNotice(settings: settings, focusShownInControlCenter: true)
            .padding()
            .frame(width: 640)
    }
#endif
