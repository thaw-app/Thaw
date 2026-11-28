//
//  GeneralSettingsPreview.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

#if DEBUG
    import SwiftUI
    import ThawUI

    /// Only for the canvas: what the General rows need beyond a preview app state.
    @MainActor
    enum GeneralPreviewSettings {
        /// Holds the preview's login item, so the toggle remembers its state without
        /// ServiceManagement being asked or told anything.
        @MainActor
        final class LoginItem {
            var isEnabled: Bool

            init(isEnabled: Bool) {
                self.isEnabled = isEnabled
            }
        }

        /// A launch at login setting that keeps its value in `item` instead of in the system.
        static func launchAtLogin(_ item: LoginItem = LoginItem(isEnabled: false)) -> LaunchAtLoginSetting {
            LaunchAtLoginSetting(
                readStatus: { await item.isEnabled },
                writeStatus: { item.isEnabled = $0 }
            )
        }
    }

    /// Draws General rows in the form and section they sit in in Settings, against a
    /// preview app state that is never started.
    struct GeneralSettingsPreview<Content: View>: View {
        private let prepare: (AppState) -> Void
        private let content: (AppState) -> Content

        init(
            prepare: @escaping (AppState) -> Void = { _ in /* Nothing to add. */ },
            @ViewBuilder content: @escaping (AppState) -> Content
        ) {
            self.prepare = prepare
            self.content = content
        }

        var body: some View {
            SettingsPagePreview(prepare: prepare) { appState in
                ThawForm {
                    ThawSection {
                        content(appState)
                    }
                }
            }
        }
    }
#endif
