//
//  PunktoIntents.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppIntents
import PunktoApp

// The Shortcuts actions, for Shortcuts, Spotlight, Siri and Control Center. Each sends the punkto://
// request of the same name. macOS reads their text from the app's catalog, so they live in the app.

struct ToggleHiddenAppsIntent: AppIntent {
    static nonisolated(unsafe) var title: LocalizedStringResource = "Toggle Hidden Apps"
    static nonisolated(unsafe) var description: IntentDescription? = IntentDescription(
        "Show the menu bar apps Punkto hides, or hide them again."
    )

    @MainActor
    func perform() async throws -> some IntentResult {
        PunktoRequests.send(.toggle)
        return .result()
    }
}

struct ShowHiddenAppsIntent: AppIntent {
    static nonisolated(unsafe) var title: LocalizedStringResource = "Show Hidden Apps"
    static nonisolated(unsafe) var description: IntentDescription? = IntentDescription(
        "Show the menu bar apps Punkto hides. Does nothing when they're already shown."
    )

    @MainActor
    func perform() async throws -> some IntentResult {
        PunktoRequests.send(.show)
        return .result()
    }
}

struct HideAppsIntent: AppIntent {
    static nonisolated(unsafe) var title: LocalizedStringResource = "Hide Apps"
    static nonisolated(unsafe) var description: IntentDescription? = IntentDescription(
        "Hide the menu bar apps you chose in Punkto. Does nothing when they're already hidden."
    )

    @MainActor
    func perform() async throws -> some IntentResult {
        PunktoRequests.send(.hide)
        return .result()
    }
}
