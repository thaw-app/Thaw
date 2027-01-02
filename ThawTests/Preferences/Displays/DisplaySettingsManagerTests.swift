//
//  DisplaySettingsManagerTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// The per-display settings model on its own, with settings in a throwaway suite.
/// No manager here is wired to an AppState, so no spacing is ever applied.
@MainActor
@Suite("Display settings manager", .serialized, .scratchDefaults)
struct DisplaySettingsManagerTests {
    private static let uuid = "TEST-DISPLAY-UUID"

    /// A manager that starts from an empty saved dictionary, so the system's
    /// own spacing value never seeds anything.
    private func makeManager(
        configurations: [String: DisplayThawBarConfiguration] = [:]
    ) throws -> DisplaySettingsManager {
        try Defaults.set(JSONEncoder().encode(configurations), forKey: .displayThawBarConfigurations)
        return DisplaySettingsManager()
    }

    private func stored<T: Decodable>(_ type: T.Type, _ key: Defaults.Key) throws -> T {
        try JSONDecoder().decode(type, from: #require(Defaults.data(forKey: key)))
    }

    @Test("Saved configurations, template, known displays and spacing settings load at start")
    func loadsSavedState() throws {
        let config = DisplayThawBarConfiguration.defaultConfiguration.withUseThawBar(true).withGridColumns(6)
        let global = DisplayThawBarConfiguration.defaultConfiguration.withThawBarLocation(.mousePointer)
        try Defaults.set(JSONEncoder().encode(global), forKey: .globalDisplayConfiguration)
        try Defaults.set(
            JSONEncoder().encode(["A": KnownDisplay(name: "Studio", hasNotch: false), "B": KnownDisplay(name: "  ", hasNotch: true)]),
            forKey: .knownDisplays
        )
        Defaults.set(false, forKey: .confirmSpacingRelaunch)
        Defaults.set(SpacingProfileSaveScope.allProfiles.rawValue, forKey: .unconfirmedSpacingProfileScope)

        let manager = try makeManager(configurations: [Self.uuid: config])

        #expect(manager.configurations == [Self.uuid: config])
        #expect(manager.globalConfiguration == global)
        #expect(manager.knownDisplays == ["A": KnownDisplay(name: "Studio", hasNotch: false)], "blank names are dropped")
        #expect(manager.confirmSpacingRelaunch == false)
        #expect(manager.unconfirmedSpacingProfileScope == .allProfiles)
        #expect(manager.lastPersistenceFailure == nil)
    }

    @Test("Always-show inputs report the saved configurations and the wide-display rule, and follow the rule")
    func alwaysShowInputsFollowTheRule() throws {
        let config = DisplayThawBarConfiguration.defaultConfiguration.withUseThawBar(true)
        let manager = try makeManager(configurations: [Self.uuid: config])
        manager.wideDisplayRule.isEnabled = true
        manager.wideDisplayRule.minimumWidth = 3000

        #expect(manager.alwaysShowInputs == .init(
            configurations: [Self.uuid: config], isWideRuleEnabled: true, wideRuleMinimumWidth: 3000
        ))

        manager.wideDisplayRule.minimumWidth = 2560
        #expect(manager.alwaysShowInputs.wideRuleMinimumWidth == 2560)
    }

    @Test("Stored values that cannot be decoded are ignored")
    func ignoresGarbage() {
        Defaults.set(Data("x".utf8), forKey: .displayThawBarConfigurations)
        Defaults.set(Data("x".utf8), forKey: .globalDisplayConfiguration)
        Defaults.set(Data("x".utf8), forKey: .knownDisplays)
        Defaults.set("nonsense", forKey: .unconfirmedSpacingProfileScope)
        Defaults.set("nonsense", forKey: .spacingApplyMode)

        let manager = DisplaySettingsManager()

        #expect(manager.configurations.isEmpty)
        #expect(manager.globalConfiguration == .defaultConfiguration)
        #expect(manager.knownDisplays.isEmpty)
        #expect(manager.unconfirmedSpacingProfileScope == Defaults.DefaultValue.unconfirmedSpacingProfileScope)
        #expect(manager.spacingApplyMode == Defaults.DefaultValue.spacingApplyMode)
    }

    @Test("Each setting writes through to Defaults when it changes")
    func persistsChanges() throws {
        let manager = try makeManager()
        let config = DisplayThawBarConfiguration.defaultConfiguration.withAlwaysShowHiddenItems(true)

        manager.configurations = [Self.uuid: config]
        manager.globalConfiguration = config
        manager.knownDisplays = [Self.uuid: KnownDisplay(name: "Desk", hasNotch: true)]
        manager.confirmSpacingRelaunch = !Defaults.DefaultValue.confirmSpacingRelaunch
        manager.unconfirmedSpacingProfileScope = .allProfiles
        let otherMode = SpacingApplyMode.allCases.first { $0 != manager.spacingApplyMode }
        if let otherMode {
            manager.spacingApplyMode = otherMode
            #expect(Defaults.string(forKey: .spacingApplyMode) == otherMode.rawValue)
        }

        #expect(try stored([String: DisplayThawBarConfiguration].self, .displayThawBarConfigurations) == [Self.uuid: config])
        #expect(try stored(DisplayThawBarConfiguration.self, .globalDisplayConfiguration) == config)
        #expect(try stored([String: KnownDisplay].self, .knownDisplays)[Self.uuid]?.name == "Desk")
        #expect(Defaults.bool(forKey: .confirmSpacingRelaunch) == !Defaults.DefaultValue.confirmSpacingRelaunch)
        #expect(Defaults.string(forKey: .unconfirmedSpacingProfileScope) == "allProfiles")

        let reloaded = DisplaySettingsManager()
        #expect(reloaded.configurations == [Self.uuid: config])
        #expect(reloaded.globalConfiguration == config)
        #expect(reloaded.unconfirmedSpacingProfileScope == .allProfiles)
    }

    /// JSON has no spelling for NaN, so this is the one value the encoder refuses.
    @Test("A configuration that cannot be encoded is reported and leaves the stored value")
    func unencodableConfigurationIsReported() throws {
        let good = DisplayThawBarConfiguration.defaultConfiguration.withGridColumns(6)
        let manager = try makeManager(configurations: [Self.uuid: good])
        let unencodable = DisplayThawBarConfiguration(
            useThawBar: false,
            thawBarLocation: .dynamic,
            alwaysShowHiddenItems: false,
            thawBarLayout: .horizontal,
            gridColumns: 4,
            itemSpacingOffset: .nan,
            thawBarItemScale: 1
        )

        manager.configurations = [Self.uuid: unencodable]

        #expect(manager.lastPersistenceFailure != nil)
        #expect(try stored([String: DisplayThawBarConfiguration].self, .displayThawBarConfigurations) == [Self.uuid: good])

        manager.configurations = [Self.uuid: good.withUseThawBar(true)]
        #expect(manager.lastPersistenceFailure == nil)
    }

    @Test("A display with no entry of its own resolves to the template")
    func resolution() throws {
        let own = DisplayThawBarConfiguration.defaultConfiguration.withUseThawBar(true)
        let manager = try makeManager(configurations: [Self.uuid: own])
        manager.globalConfiguration = DisplayThawBarConfiguration.defaultConfiguration.withGridColumns(9)

        #expect(manager.configuration(forUUID: Self.uuid) == own)
        #expect(manager.configuration(forUUID: "other") == manager.globalConfiguration)
        #expect(DisplaySettingsManager.resolvedConfiguration(displayUUID: nil, configurations: [Self.uuid: own], globalConfiguration: .defaultConfiguration) == .defaultConfiguration)
        #expect(manager.configuration(for: 0xFFFF_FFF0) == manager.globalConfiguration, "an unknown display ID has no UUID")
        #expect(!manager.useThawBar(for: 0xFFFF_FFF0))
        #expect(manager.thawBarLocation(for: 0xFFFF_FFF0) == manager.globalConfiguration.thawBarLocation)
        #expect(!manager.alwaysShowHiddenItems(for: 0xFFFF_FFF0))
    }

    @Test("Updating a display starts from its resolved configuration")
    func updateConfiguration() throws {
        let manager = try makeManager()
        manager.globalConfiguration = DisplayThawBarConfiguration.defaultConfiguration.withGridColumns(5)
        manager.updateConfiguration(forDisplayUUID: Self.uuid) { $0.withUseThawBar(true) }
        #expect(manager.configurations[Self.uuid]?.useThawBar == true)
        #expect(manager.configurations[Self.uuid]?.gridColumns == 5)
    }

    @Test("Apply to all copies the template onto every known display, connected or not")
    func applyGlobalToAll() throws {
        let manager = try makeManager()
        manager.knownDisplays = ["OFFLINE": KnownDisplay(name: "Offline", hasNotch: false)]
        manager.globalConfiguration = DisplayThawBarConfiguration.defaultConfiguration.withThawBarLayout(.grid)

        let targets = manager.applyGlobalToAllKnownDisplays()

        #expect(targets.contains("OFFLINE"))
        for uuid in targets {
            #expect(manager.configurations[uuid] == manager.globalConfiguration)
        }
    }

    @Test("Known displays that are not connected are listed after connected ones")
    func displaysList() throws {
        let manager = try makeManager()
        manager.knownDisplays = [
            "Z": KnownDisplay(name: "Zeta", hasNotch: false),
            "Y": KnownDisplay(name: "Alpha", hasNotch: true),
        ]
        let offline = manager.displays.filter { !$0.isConnected }
        #expect(offline.map(\.name) == ["Alpha", "Zeta"])
        #expect(offline.allSatisfy { $0.displayID == nil })
        #expect(offline.first?.hasNotch == true)
        let connected = manager.displays.filter(\.isConnected)
        #expect(connected.count == manager.connectedDisplays().count)
        let leading = manager.displays.prefix(connected.count).allSatisfy(\.isConnected)
        #expect(leading)
    }

    @Test("The main display leads the connected ones, whatever its name")
    func mainDisplayFirst() {
        let displays = [("B", 2, "Beta"), ("M", 3, "Main"), ("A", 1, "Alpha")].map { id, displayID, name in
            DisplaySettingsManager.DisplayInfo(id: id, displayID: UInt32(displayID), name: name, hasNotch: false, isConnected: true)
        }
        #expect(DisplaySettingsManager.listOrder(displays, mainDisplayID: 3).map(\.id) == ["M", "A", "B"])
        #expect(DisplaySettingsManager.listOrder(displays, mainDisplayID: 9).map(\.id) == ["A", "B", "M"])
    }

    @Test("The wide display rule turns always-show on somewhere")
    func alwaysShowAnywhere() throws {
        let manager = try makeManager()
        manager.wideDisplayRule.isEnabled = true
        #expect(manager.isAlwaysShowEnabledOnAnyDisplay)
    }

    @Test("Assigning configurations as write-only clears the reason afterwards")
    func assignWriteOnly() throws {
        let manager = try makeManager()
        let config = DisplayThawBarConfiguration.defaultConfiguration.withItemSpacingOffset(3)
        manager.assignConfigurations([Self.uuid: config], writeOnly: true)
        #expect(manager.configurations[Self.uuid] == config)
        #expect(manager.writeOnlyConfigurationsReason == nil)
        manager.assignConfigurations([:], writeOnly: false)
        #expect(manager.configurations.isEmpty)
    }

    @Test("A display change with no app state applies nothing")
    func displayChangeWithoutAppState() throws {
        let manager = try makeManager()
        manager.lastAppliedActiveDisplayUUID = "stale"
        manager.applySpacingForDisplayChange()
        #expect(manager.lastAppliedActiveDisplayUUID == "stale", "without an app state nothing is applied")
        manager.reapplySpacing(forDisplayUUID: "not the active display")
        #expect(!manager.isReapplyingSpacing)
    }

    // MARK: Spacing decisions

    @Test("Only a display change, seeding or a display profile switch saves spacing without relaunching")
    func relaunchReasons() {
        #expect(!DisplaySettingsManager.spacingApplyRelaunchesApps(reason: "screenParametersChanged"))
        #expect(!DisplaySettingsManager.spacingApplyRelaunchesApps(reason: "displaySeeded"))
        #expect(!DisplaySettingsManager.spacingApplyRelaunchesApps(reason: DisplaySettingsManager.displayProfileSwitchReason))
        #expect(DisplaySettingsManager.spacingApplyRelaunchesApps(reason: "configurationsChanged"))
        #expect(DisplaySettingsManager.configurationsChangeReason(writeOnlyReason: nil) == "configurationsChanged")
        #expect(DisplaySettingsManager.configurationsChangeReason(writeOnlyReason: "x") == "x")
        #expect(DisplaySettingsManager.displayChangeSpacingReason(currentActiveDisplayUUID: "a", lastAppliedActiveDisplayUUID: "a") == nil)
        #expect(DisplaySettingsManager.displayChangeSpacingReason(currentActiveDisplayUUID: "a", lastAppliedActiveDisplayUUID: "b") == "screenParametersChanged")
        #expect(DisplaySettingsManager.needsSpacingRelaunchConfirmation(applyMode: .relaunchApps, confirmationsEnabled: true))
        #expect(!DisplaySettingsManager.needsSpacingRelaunchConfirmation(applyMode: .relaunchApps, confirmationsEnabled: false))
    }
}

/// The immutable per-display configuration value.
@Suite("Display Thaw Bar configuration")
struct DisplayThawBarConfigurationTests {
    @Test("Each with-method changes one field and keeps the rest")
    func withMethods() {
        let base = DisplayThawBarConfiguration.defaultConfiguration
        let changed = base
            .withUseThawBar(true)
            .withThawBarLocation(.leftAligned)
            .withAlwaysShowHiddenItems(true)
            .withThawBarLayout(.vertical)
            .withGridColumns(6)
            .withItemSpacingOffset(-3)
            .withThawBarItemScale(0.8)
        #expect(changed.useThawBar)
        #expect(changed.thawBarLocation == .leftAligned)
        #expect(changed.alwaysShowHiddenItems)
        #expect(changed.thawBarLayout == .vertical)
        #expect(changed.gridColumns == 6)
        #expect(changed.itemSpacingOffset == -3)
        #expect(changed.thawBarItemScale == 0.8)
        #expect(base.withUseThawBar(false) == base)
    }

    @Test("Columns, spacing and item size are clamped to their ranges")
    func clamping() {
        let base = DisplayThawBarConfiguration.defaultConfiguration
        #expect(base.withGridColumns(0).gridColumns == 2)
        #expect(base.withGridColumns(50).gridColumns == 10)
        #expect(base.withItemSpacingOffset(40).itemSpacingOffset == 16)
        #expect(base.withItemSpacingOffset(-40).itemSpacingOffset == -16)
        #expect(base.withThawBarItemScale(0.1).thawBarItemScale == ThawBarItemSize.minimumScale)
        #expect(base.withThawBarItemScale(3).thawBarItemScale == ThawBarItemSize.maximumScale)
        #expect(base.withThawBarItemScale(.nan).thawBarItemScale == ThawBarItemSize.defaultScale)
        #expect(base.withThawBarItemSpacing(40).thawBarItemSpacing == 24)
        #expect(base.withThawBarItemSpacing(-1).thawBarItemSpacing == 0)
        #expect(base.withThawBarItemSpacing(3.6).thawBarItemSpacing == 4)
        #expect(base.withThawBarItemSpacing(.nan).thawBarItemSpacing == ThawBarItemSize.defaultItemSpacing)
        #expect(base.withThawBarTrimsItemMargins(true).thawBarTrimsItemMargins)
    }

    @Test("Older entries without layout, columns, spacing or item size decode with defaults and clamps")
    func decodesOlderEntries() throws {
        let old = try JSONDecoder().decode(
            DisplayThawBarConfiguration.self,
            from: Data(#"{"useIceBar": true, "iceBarLocation": 2, "alwaysShowHiddenItems": false}"#.utf8)
        )
        #expect(old.useThawBar)
        #expect(old.thawBarLocation == .thawIcon)
        #expect(old.thawBarLayout == .horizontal)
        #expect(old.gridColumns == 4)
        #expect(old.itemSpacingOffset == 0)
        #expect(old.thawBarItemScale == 1, "a bar saved before the setting keeps the menu bar's size")
        #expect(old.thawBarItemSpacing == 0, "a bar saved before the setting adds no gap, so it looks like the menu bar")
        #expect(!old.thawBarTrimsItemMargins, "a bar saved before the setting keeps its pictures whole")
        #expect(!old.thawBarShowsItemNames, "and shows no names")

        let wild = try JSONDecoder().decode(
            DisplayThawBarConfiguration.self,
            from: Data(#"{"useIceBar": false, "iceBarLocation": 0, "alwaysShowHiddenItems": true, "gridColumns": 99, "itemSpacingOffset": -99, "thawBarItemScale": 0.2}"#.utf8)
        )
        #expect(wild.gridColumns == 10)
        #expect(wild.itemSpacingOffset == -16)
        #expect(wild.thawBarItemScale == ThawBarItemSize.minimumScale)
        #expect(wild.thawBarItemSpacing == 0, "no added gap, whatever the offset")
    }

    @Test("A bar saved before the spacing setting adds no gap whatever its offset, and saved values are clamped")
    func decodesItemSpacing() throws {
        func decode(_ fields: String) throws -> DisplayThawBarConfiguration {
            try JSONDecoder().decode(
                DisplayThawBarConfiguration.self,
                from: Data(#"{"useIceBar": true, "iceBarLocation": 0, "alwaysShowHiddenItems": false, \#(fields)}"#.utf8)
            )
        }
        #expect(try decode(#""itemSpacingOffset": -14"#).thawBarItemSpacing == 0)
        #expect(try decode(#""itemSpacingOffset": 5"#).thawBarItemSpacing == 0)
        #expect(try decode(#""itemSpacingOffset": -14, "thawBarItemSpacing": 6"#).thawBarItemSpacing == 6, "a saved gap wins")
        #expect(try decode(#""thawBarItemSpacing": 99"#).thawBarItemSpacing == 24)
        #expect(try decode(#""thawBarItemSpacing": -2"#).thawBarItemSpacing == 0)
        #expect(try decode(#""thawBarTrimsItemMargins": true"#).thawBarTrimsItemMargins)
        let saved = DisplayThawBarConfiguration.defaultConfiguration.withThawBarItemSpacing(5).withThawBarTrimsItemMargins(true)
            .withThawBarShowsItemNames(true)
        #expect(try JSONDecoder().decode(DisplayThawBarConfiguration.self, from: JSONEncoder().encode(saved)) == saved)
    }

    @Test("A saved item size loads as it was, and only one past 200% is clamped", arguments: [
        (0.6, 0.6), (0.8, 0.8), (1.0, 1.0), (1.5, 1.5), (2.0, 2.0), (2.5, 2.0),
    ])
    func decodesItemScale(saved: Double, loaded: Double) throws {
        let data = Data(#"{"useIceBar": true, "iceBarLocation": 0, "alwaysShowHiddenItems": false, "thawBarItemScale": \#(saved)}"#.utf8)
        #expect(try JSONDecoder().decode(DisplayThawBarConfiguration.self, from: data).thawBarItemScale == loaded)
        let configuration = DisplayThawBarConfiguration.defaultConfiguration.withThawBarItemScale(saved)
        #expect(try JSONDecoder().decode(DisplayThawBarConfiguration.self, from: JSONEncoder().encode(configuration)) == configuration)
    }

    @Test("Encoding keeps the Ice-era and Thaw 2 keys")
    func encodedKeys() throws {
        let data = try JSONEncoder().encode(DisplayThawBarConfiguration.defaultConfiguration)
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == [
            "useIceBar", "iceBarLocation", "alwaysShowHiddenItems", "iceBarLayout", "gridColumns",
            "itemSpacingOffset", "thawBarItemScale", "thawBarItemSpacing", "thawBarTrimsItemMargins", "thawBarShowsItemNames", "useThawBarForAlwaysHidden",
        ])
    }

    @Test("Configurations built for connected screens cover each one with the chosen location")
    @MainActor
    func buildConfigurations() {
        let all = DisplayThawBarConfiguration.buildConfigurations(onlyOnNotched: false, location: .mousePointer)
        #expect(all.values.allSatisfy { $0.useThawBar && $0.thawBarLocation == .mousePointer })
        let notched = DisplayThawBarConfiguration.buildConfigurations(onlyOnNotched: true, location: .dynamic)
        #expect(notched.count == all.count)
        #expect(notched.values.allSatisfy { $0.thawBarLocation == .dynamic })
    }
}
