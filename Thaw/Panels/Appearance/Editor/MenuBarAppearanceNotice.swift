//
//  MenuBarAppearanceNotice.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// The one notice the appearance editor shows above its controls. The rest wait until it is dealt with.
nonisolated enum MenuBarAppearanceNotice: Equatable {
    /// The last change couldn't be saved, for this reason.
    case notSaved(String)
    /// Reduce Transparency draws the bar solid, over the look and over macOS's own background.
    case reduceTransparency
    /// macOS's Show menu bar background is on and draws over the look.
    case menuBarBackground

    /// A failed save first, since it is lost at the next restart; then what covers the look, outermost first.
    static func mostImportant(saveFailure: String?, reducesTransparency: Bool, showsMenuBarBackground: Bool) -> Self? {
        if let saveFailure { return .notSaved(saveFailure) }
        if reducesTransparency { return .reduceTransparency }
        return showsMenuBarBackground ? .menuBarBackground : nil
    }
}

/// Draws the appearance editor's notice.
struct MenuBarAppearanceNoticeView: View {
    let notice: MenuBarAppearanceNotice

    var body: some View {
        switch notice {
        case let .notSaved(failure):
            SettingsWarningPill(
                title: "Appearance change wasn’t saved",
                message: "\(failure) The menu bar shows it now, but it will be back to the last saved appearance after \(Constants.displayName) restarts.",
                systemImage: "exclamationmark.triangle.fill",
                tint: .orange
            )
        case .reduceTransparency:
            SettingsWarningPill(
                title: "Reduce Transparency is on",
                message: "macOS draws the menu bar solid while it's on, which covers this look. Turn it off to see your changes.",
                systemImage: "circle.lefthalf.filled",
                actionTitle: "Open Accessibility Settings",
                action: {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Accessibility-Settings.extension?Display") {
                        NSWorkspace.shared.open(url)
                    }
                }
            )
        case .menuBarBackground:
            SettingsWarningPill(
                title: "Show menu bar background is on",
                message: "macOS draws its own background under the menu bar, which covers this look. Turn it off to see your changes.",
                systemImage: "menubar.rectangle",
                actionTitle: "Open Menu Bar Settings",
                action: { Constants.openMenuBarSystemSettings() }
            )
        }
    }
}
