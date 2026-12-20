//
//  DisplayOverviewTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Testing
@testable import Thaw

@MainActor
@Suite("Display overview")
struct DisplayOverviewTests {
    private static let studio = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
    private static let office = "11111111-2222-3333-4444-555555555555"
    private static let base = DisplayThawBarConfiguration.defaultConfiguration

    private func rows(
        _ configuration: DisplayThawBarConfiguration = base,
        _ facts: DisplayOverview.Facts = .init()
    ) -> [DisplayOverview.Row] {
        DisplayOverview.rows(displayID: Self.studio, configuration: configuration, facts: facts)
    }

    private func row(_ kind: DisplayOverview.RowKind, in rows: [DisplayOverview.Row]) throws -> DisplayOverview.Row {
        try #require(rows.first { $0.kind == kind })
    }

    @Test("A display with nothing of its own shows spacing, hidden items and the look, and nothing it doesn't have")
    func plainDisplay() throws {
        let rows = rows(Self.base.withItemSpacingOffset(4))
        #expect(rows.map(\.kind) == [.spacing, .hiddenItems, .look])
        #expect(try row(.spacing, in: rows).value.text == "4")
        #expect(try row(.hiddenItems, in: rows).value.text == "In the menu bar")
        #expect(try row(.look, in: rows).value.text == "From Appearance")
    }

    @Test("Where hidden items appear is what the display does: the Thaw Bar wins, then either switch that keeps them shown")
    func effectiveHiddenItems() throws {
        let thawBar = try row(.hiddenItems, in: rows(Self.base.withUseThawBar(true).withAlwaysShowHiddenItems(true)))
        #expect(thawBar.value == .setting(.hiddenItems(.thawBar)))
        #expect(thawBar.destination == .init(setting: "displays.useThawBar", selection: .display(Self.studio)))

        let ownSwitch = try row(.hiddenItems, in: rows(Self.base.withAlwaysShowHiddenItems(true)))
        #expect(ownSwitch.value.text == "Always in the menu bar")
        #expect(ownSwitch.destination == .init(setting: "displays.alwaysShowHiddenItems", selection: .display(Self.studio)))

        let wide = try row(.hiddenItems, in: rows(Self.base, .init(showsEveryItemByWidth: true)))
        #expect(wide.value.text == "Always in the menu bar")
        #expect(wide.destination == .init(setting: "displays.wideDisplayRule"), "the wide display rule decides, so the row opens it")
    }

    @Test("With Built-in display only on, the look row says which display draws it, and leaves out one it can't ask")
    func lookOnBuiltInOnly() throws {
        let builtIn = try row(.look, in: rows(Self.base, .init(lookOnBuiltInDisplayOnly: true, isBuiltIn: true)))
        #expect(builtIn.value.text == "From Appearance")
        #expect(builtIn.destination.setting == "appearance.showLookOnBuiltInDisplayOnly")

        let external = try row(.look, in: rows(Self.base, .init(lookOnBuiltInDisplayOnly: true, isBuiltIn: false)))
        #expect(external.value.text == "Standard menu bar")

        let disconnected = rows(Self.base, .init(lookOnBuiltInDisplayOnly: true, isBuiltIn: nil))
        #expect(!disconnected.contains { $0.kind == .look })
    }

    @Test("A profile and Spaces with their own settings add rows that open that profile and the Spaces tab")
    func profileAndSpaces() throws {
        let profile = DisplayOverview.ProfileChoice(id: UUID(), name: "Desk")
        let rows = rows(Self.base, .init(profile: profile, spacesWithSettings: 2))
        #expect(rows.map(\.kind) == [.spacing, .hiddenItems, .look, .profile, .spaces])
        let profileRow = try row(.profile, in: rows)
        #expect(profileRow.value.text == "Desk")
        #expect(profileRow.destination == .init(setting: "profiles.switching", selection: .profile(profile.id)))
        #expect(try row(.spaces, in: rows).value.text == "2")
    }

    @Test("Every row opens a setting search knows, so it lands on a real page and row")
    func destinationsExist() {
        let all = rows(Self.base.withAlwaysShowHiddenItems(true), .init(
            lookOnBuiltInDisplayOnly: true,
            isBuiltIn: true,
            profile: .init(id: UUID(), name: "Desk"),
            spacesWithSettings: 1
        )) + rows(Self.base, .init(showsEveryItemByWidth: true)) + rows(Self.base.withUseThawBar(true))
        for row in all {
            #expect(SearchIndex.entry(withID: row.destination.setting) != nil, "\(row.destination.setting)")
        }
    }

    @Test("Copy Settings From offers only the other displays set differently")
    func copySources() {
        func display(_ id: String) -> DisplaySettingsManager.DisplayInfo {
            .init(id: id, displayID: nil, name: id, hasNotch: false, isConnected: false)
        }
        let configurations = [
            Self.studio: Self.base.withItemSpacingOffset(4),
            Self.office: Self.base.withItemSpacingOffset(4),
            "Desk": Self.base.withUseThawBar(true),
        ]
        let sources = DisplayOverview.copySources(
            for: Self.studio,
            in: [display(Self.studio), display(Self.office), display("Desk")],
            configuration: { configurations[$0] ?? Self.base }
        )
        #expect(sources.map(\.id) == ["Desk"], "the display itself and one set the same have nothing to copy")
    }

    @Test("Spaces count on their own display, or on every display when they aren't filed under one")
    func spacesOnDisplay() {
        func space(_ key: String, on display: String) -> Bridging.ManagedSpace {
            Bridging.ManagedSpace(spaceID: CGSSpaceID(key.count), persistentKey: key, displayIdentifier: display, ordinal: 1)
        }
        var choices = SpaceMenuBarChoices()
        choices.spaces["own"] = SpaceMenuBarChoice(isHidden: true)
        choices.spaces["other"] = SpaceMenuBarChoice(isAutoShowDisabled: true)
        choices.spaces["shared"] = SpaceMenuBarChoice(revealStripHeight: 4)
        let spaces = [
            space("own", on: Self.studio),
            space("plain", on: Self.studio),
            space("other", on: Self.office),
            space("shared", on: "Main"),
        ]
        let count = DisplayOverview.spacesWithSettings(
            on: Self.studio,
            knownDisplayIDs: [Self.studio, Self.office],
            choices: choices,
            spaces: spaces
        )
        #expect(count == 2, "its own Space with a choice, and the shared one")
    }
}

@MainActor
@Suite("Display comparison")
struct DisplayComparisonTests {
    private static let base = DisplayThawBarConfiguration.defaultConfiguration

    @Test("Two displays set alike have no differences")
    func alike() {
        #expect(DisplayComparison.differences(Self.base, profile: "Desk", Self.base, profile: "Desk").isEmpty)
    }

    @Test("Only the settings that differ are listed, in settings order, with each display's value")
    func differences() {
        let first = Self.base.withItemSpacingOffset(-16).withUseThawBar(true).withGridColumns(4)
        let second = Self.base.withItemSpacingOffset(16).withGridColumns(6)
        let differences = DisplayComparison.differences(first, profile: nil, second, profile: "Desk")
        #expect(differences.map(\.setting) == [.spacing, .hiddenItems, .thawBar(.gridColumns), .profile])
        #expect(differences.map(\.first.text) == ["None", "In the \(Constants.displayName) Bar", "4", "None"])
        #expect(differences.map(\.second.text) == ["Max", "In the menu bar", "6", "Desk"])
    }

    @Test("A setting left out of the comparison is never listed")
    func leavesOutAlwaysHidden() {
        let first = Self.base.withUseThawBarForAlwaysHidden(true)
        let settings = DisplaySetting.compared(alwaysHiddenSectionIsOn: false)
        #expect(DisplayComparison.differences(first, profile: nil, Self.base, profile: nil, settings: settings).isEmpty)
        #expect(DisplayComparison.differences(first, profile: nil, Self.base, profile: nil).map(\.setting) == [.alwaysHiddenInThawBar])
    }
}
