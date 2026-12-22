//
//  DisplayChangeSpacingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Display change spacing", .serialized)
struct DisplayChangeSpacingTests {
    @Test("The seed step seeds the display settings and applies nothing")
    func seedStepSeeds() {
        let spacing = RecordingSpacing()
        let effects = MenuBarDisplayChangeEffects(displaySettings: spacing)

        effects.seedDisplayConfigurations()

        #expect(spacing.calls == [.seed])
    }

    @Test("The spacing step applies the display settings' spacing and seeds nothing")
    func applyStepApplies() {
        let spacing = RecordingSpacing()
        let effects = MenuBarDisplayChangeEffects(displaySettings: spacing)

        effects.applyDisplaySpacing()

        #expect(spacing.calls == [.apply])
    }

    @Test(
        "A display change keeping the active display applies no spacing",
        arguments: [("display-a", "display-a"), (nil, nil)] as [(String?, String?)]
    )
    func unchangedActiveDisplaySkips(current: String?, last: String?) {
        #expect(DisplaySettingsManager.displayChangeSpacingReason(
            currentActiveDisplayUUID: current,
            lastAppliedActiveDisplayUUID: last
        ) == nil)
    }

    @Test(
        "A display change moving the menu bar writes spacing without relaunching apps",
        arguments: [("display-b", "display-a"), ("display-a", nil), (nil, "display-a")] as [(String?, String?)]
    )
    func changedActiveDisplayWritesOnly(current: String?, last: String?) throws {
        let reason = try #require(DisplaySettingsManager.displayChangeSpacingReason(
            currentActiveDisplayUUID: current,
            lastAppliedActiveDisplayUUID: last
        ))
        #expect(!DisplaySettingsManager.spacingApplyRelaunchesApps(reason: reason))
    }

    @Test("Seeding gives each connected display the global template and records its name", .scratchDefaults)
    func seedingCopiesTheTemplate() throws {
        let connected = namedConnectedDisplayUUIDs()
        try #require(!connected.isEmpty, "needs a connected display")
        let manager = DisplaySettingsManager()
        manager.globalConfiguration = DisplayThawBarConfiguration.defaultConfiguration.withItemSpacingOffset(3)
        manager.configurations = [:]
        manager.knownDisplays = [:]

        manager.seedConnectedDisplays()

        for uuid in connected {
            #expect(manager.configurations[uuid] == manager.globalConfiguration)
            #expect(manager.knownDisplays[uuid] != nil)
        }
    }

    /// Every display is seeded first, so setup has no spacing to apply to this Mac.
    @Test("Setup hands on the saved spacing mode and records the connected displays", .scratchDefaults)
    func setupRecordsDisplays() throws {
        let connected = namedConnectedDisplayUUIDs()
        try #require(!connected.isEmpty, "needs a connected display")
        let manager = DisplaySettingsManager()
        manager.spacingApplyMode = .writeOnly
        manager.configurations = Dictionary(uniqueKeysWithValues: connected.map { ($0, manager.globalConfiguration) })
        manager.knownDisplays = [:]
        let appState = AppState()

        manager.performSetup(with: appState)

        #expect(appState.spacingManager.spacingApplyMode == .writeOnly)
        #expect(Set(manager.knownDisplays.keys) == Set(connected))
    }

    private func namedConnectedDisplayUUIDs() -> [String] {
        NSScreen.managedScreens.compactMap { screen in
            guard !screen.localizedName.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return Bridging.getDisplayUUIDString(for: screen.displayID)
        }
    }
}

@MainActor
private final class RecordingSpacing: DisplayChangeSpacing {
    enum Call: Equatable {
        case seed
        case apply
    }

    private(set) var calls: [Call] = []

    func seedConnectedDisplays() {
        calls.append(.seed)
    }

    func applySpacingForDisplayChange() {
        calls.append(.apply)
    }
}
