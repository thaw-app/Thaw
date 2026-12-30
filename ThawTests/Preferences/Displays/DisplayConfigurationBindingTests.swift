//
//  DisplayConfigurationBindingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// The bindings the Thaw Bar page and the Displays Template tab edit through.
/// No manager here is wired to an AppState, so no spacing is ever applied.
@MainActor
@Suite("Display configuration bindings", .serialized, .scratchDefaults)
struct DisplayConfigurationBindingTests {
    private static let uuid = "TEST-DISPLAY-UUID"

    private func makeManager() throws -> DisplaySettingsManager {
        let configurations = [Self.uuid: DisplayThawBarConfiguration.defaultConfiguration]
        try Defaults.set(JSONEncoder().encode(configurations), forKey: .displayThawBarConfigurations)
        Defaults.removeObject(forKey: .globalDisplayConfiguration)
        return DisplaySettingsManager()
    }

    @Test("Editing the template changes only the template, so no display moves")
    func templateEditLeavesDisplays() throws {
        let manager = try makeManager()
        let binding = manager.binding(for: .template, \.thawBarLocation) { $0.withThawBarLocation($1) }

        binding.wrappedValue = .leftAligned

        #expect(manager.globalConfiguration.thawBarLocation == .leftAligned)
        #expect(manager.configuration(forUUID: Self.uuid).thawBarLocation == .dynamic)
        #expect(binding.wrappedValue == .leftAligned)
    }

    @Test("Editing a display changes only that display, and leaves the template alone")
    func displayEditLeavesTemplate() throws {
        let manager = try makeManager()
        let target = DisplaySettingsManager.ConfigurationTarget.display(Self.uuid)
        let binding = manager.binding(for: target, \.gridColumns) { $0.withGridColumns($1) }

        binding.wrappedValue = 7

        #expect(manager.configuration(forUUID: Self.uuid).gridColumns == 7)
        #expect(manager.configuration(for: target).gridColumns == 7)
        #expect(manager.globalConfiguration.gridColumns == DisplayThawBarConfiguration.defaultConfiguration.gridColumns)
    }

    @Test("The Thaw Bar controls' bindings each write their own field of the display they were made for")
    func thawBarBindingsWriteTheirFields() throws {
        let manager = try makeManager()
        let target = DisplaySettingsManager.ConfigurationTarget.display(Self.uuid)
        let bindings = manager.thawBarBindings(for: target)

        bindings.alwaysShowHiddenItems.wrappedValue = true
        bindings.useThawBar.wrappedValue = true
        bindings.location.wrappedValue = .leftAligned
        bindings.layout.wrappedValue = .grid
        bindings.gridColumns.wrappedValue = 6
        bindings.itemScale.wrappedValue = ThawBarItemSize.minimumScale
        bindings.itemSpacing.wrappedValue = 4
        bindings.trimsItemMargins.wrappedValue = true

        let expected = DisplayThawBarConfiguration.defaultConfiguration
            .withAlwaysShowHiddenItems(true)
            .withUseThawBar(true)
            .withThawBarLocation(.leftAligned)
            .withThawBarLayout(.grid)
            .withGridColumns(6)
            .withThawBarItemScale(ThawBarItemSize.minimumScale)
            .withThawBarItemSpacing(4)
            .withThawBarTrimsItemMargins(true)
        #expect(manager.configuration(forUUID: Self.uuid) == expected)
        #expect(manager.globalConfiguration == .defaultConfiguration)
        #expect(bindings.gridColumns.wrappedValue == 6)
    }

    @Test("The template's Thaw Bar bindings leave every display alone")
    func templateThawBarBindingsLeaveDisplays() throws {
        let manager = try makeManager()
        let bindings = manager.thawBarBindings(for: .template)

        bindings.useThawBar.wrappedValue = true
        bindings.trimsItemMargins.wrappedValue = true

        #expect(manager.globalConfiguration.useThawBar)
        #expect(manager.globalConfiguration.thawBarTrimsItemMargins)
        #expect(manager.configuration(forUUID: Self.uuid) == .defaultConfiguration)
    }

    @Test("Constant bindings read the configuration they were made from and ignore writes")
    func constantBindings() {
        let configuration = DisplayThawBarConfiguration.defaultConfiguration
            .withUseThawBar(true)
            .withThawBarLayout(.vertical)
            .withGridColumns(3)
        let bindings = ThawBarConfigurationBindings.constant(configuration)

        bindings.useThawBar.wrappedValue = false

        #expect(bindings.useThawBar.wrappedValue)
        #expect(bindings.layout.wrappedValue == .vertical)
        #expect(bindings.gridColumns.wrappedValue == 3)
        #expect(bindings.location.wrappedValue == configuration.thawBarLocation)
        #expect(bindings.trimsItemMargins.wrappedValue == configuration.thawBarTrimsItemMargins)
    }
}
