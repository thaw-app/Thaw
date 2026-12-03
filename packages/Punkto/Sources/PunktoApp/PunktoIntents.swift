//
//  PunktoIntents.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppIntents

/// The Shortcuts actions, for Shortcuts, Spotlight, Siri and Control Center. Each sends the
/// punkto:// request of the same name, so a link and an action always do the same thing.
public struct PunktoAppIntentsPackage: AppIntentsPackage {}

public struct ToggleHiddenAppsIntent: AppIntent {
    public static nonisolated(unsafe) var title: LocalizedStringResource = "Toggle Hidden Apps"
    public static nonisolated(unsafe) var description: IntentDescription? = IntentDescription(
        "Show the menu bar apps Punkto hides, or hide them again."
    )

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        PunktoRequests.send(.toggle)
        return .result()
    }
}

public struct ShowHiddenAppsIntent: AppIntent {
    public static nonisolated(unsafe) var title: LocalizedStringResource = "Show Hidden Apps"
    public static nonisolated(unsafe) var description: IntentDescription? = IntentDescription(
        "Show the menu bar apps Punkto hides. Does nothing when they're already shown."
    )

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        PunktoRequests.send(.show)
        return .result()
    }
}

public struct HideAppsIntent: AppIntent {
    public static nonisolated(unsafe) var title: LocalizedStringResource = "Hide Apps"
    public static nonisolated(unsafe) var description: IntentDescription? = IntentDescription(
        "Hide the menu bar apps you chose in Punkto. Does nothing when they're already hidden."
    )

    public init() {}

    @MainActor
    public func perform() async throws -> some IntentResult {
        PunktoRequests.send(.hide)
        return .result()
    }
}
