//
//  VisibilitySettingsPreview.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

#if DEBUG
    import SwiftUI

    /// Only for the canvas: redirects process-wide defaults before creating the preview's model.
    /// No settings setup or menu bar managers are started.
    @MainActor
    enum VisibilityPreviewSettings {
        static let defaultSuiteName = "com.stonerl.Thaw.visibility-previews"

        /// Tests pass a scratch suite so no preferences file is left behind.
        static func make(suiteName domain: String = defaultSuiteName) -> VisibilitySettings {
            PreviewDefaults.use(emptySuite: domain)
            let settings = VisibilitySettings()
            settings.showOnHover = true
            settings.showMenuBarTooltips = true
            settings.autoRehide = true
            settings.rehideStrategy = .timed
            settings.enableRecordingWatch = true
            return settings
        }
    }
#endif
