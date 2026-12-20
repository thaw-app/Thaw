//
//  DisplaySpacingPromptAnswer.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension DisplaySettingsManager {
    /// Makes a "Don't ask again" answer to the spacing prompt stick: Apply turns confirmations off.
    /// Cancel switches to writeOnly, because turning confirmations off would relaunch apps unasked.
    func rememberSpacingRelaunchAnswer(approved: Bool) {
        if approved {
            confirmSpacingRelaunch = false
        } else {
            spacingApplyMode = .writeOnly
        }
    }

    /// The prompt's text. Simple Mode hides the setting that "Don't ask again" changes, so the text says where to
    /// change it back.
    static func spacingRelaunchPromptText(simpleMode: Bool) -> String {
        let text = String(localized: "Applying spacing relaunches apps with menu bar items so they can read the saved value. Save your work first; unsaved input or progress may be lost.")
        guard simpleMode else { return text }
        return text + " " + String(localized: "To be asked again, choose Ask before restarting menu bar apps under When spacing changes in All Settings \(Constants.menuArrow) Displays.")
    }
}
