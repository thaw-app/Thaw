//
//  SettingsRowsPreview.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

#if DEBUG
    import Foundation
    import SwiftUI
    import ThawUI

    /// Only for the canvas: keeps a preview's settings out of the app's own preferences.
    @MainActor
    enum PreviewDefaults {
        /// Empties the suite and points the process-wide defaults at it. Call it before creating a settings model.
        static func use(emptySuite name: String) {
            guard let store = UserDefaults(suiteName: name) else {
                preconditionFailure("Could not create the preview preferences \(name)")
            }
            store.removePersistentDomain(forName: name)
            Defaults.store = store
        }
    }

    /// Gives settings rows interactive state and the same form layout they use in Settings.
    struct SettingsRowsPreview<Model, Content: View>: View {
        @State private var settings: Model
        private let height: CGFloat
        private let content: (Model) -> Content

        init(_ settings: Model, height: CGFloat, @ViewBuilder content: @escaping (Model) -> Content) {
            _settings = State(initialValue: settings)
            self.height = height
            self.content = content
        }

        var body: some View {
            ThawForm {
                ThawSection {
                    content(settings)
                }
            }
            .frame(width: 680, height: height)
        }
    }
#endif
