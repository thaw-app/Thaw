//
//  ThawBarOverflowedAppTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import Testing
@testable import Thaw

/// Under Native hiding the Thaw Bar lists an overflowed app whole and in its saved order.
@Suite("Thaw Bar lists an overflowed app whole, in saved order")
struct ThawBarOverflowedAppTests {
    private static func item(_ identifier: String) throws -> MenuBarItem {
        try #require(LayoutAbsentItems.standIn(for: identifier))
    }

    private static func istat(_ readout: String) -> String {
        "com.bjango.istatmenus.status:com.bjango.istatmenus.\(readout)"
    }

    private static let tailscale = "io.tailscale.ipn.macsys:Item-0"
    private static let cleanShot = "pl.maketheweb.cleanshotx:Item-0"
    private static let cryptomator = "org.cryptomator:Item-0"
    private static let onePassword = "com.1password.1password:Item-0"
    private static let pill = "com.apple.MenuBarAgent:av-module-pill-BF9B7D10-B44C-41BB-AFC1-E2C1E4D719A8"

    /// The saved Visible order from the field, pills included as the file held them.
    private static let visible = [
        pill, "com.stonerl.Thaw:Thaw.ControlItem.Visible", "com.stonerl.Thaw.extra.timemachine:Thaw.Extra.TimeMachine",
        istat("sensors"), istat("memory"), istat("cpu"), istat("network"), istat("weather"),
        onePassword, "com.getdropbox.dropbox:Item-0", "com.apple.MenuBarAgent:com.apple.menuextra.clock",
    ]
    private static let hidden = [tailscale, cleanShot, cryptomator]

    private static func ids(_ items: [MenuBarItem]) -> [String] {
        items.map(\.uniqueIdentifier)
    }

    private static func listing(_ shown: [String], present: [String]) throws -> [String] {
        let saved = Set(visible)
        let completed = try ThawBarItems.completingOverflowedApps(shown.map(item), visible: visible, present: Set(present)) {
            saved.contains($0.uniqueIdentifier)
        }
        return ids(LayoutDisplayedItems.authoredOrdered(completed, own: hidden, visible: visible))
    }

    @Test("Field: the inventory holds weather and network at old seats; all five readouts list in saved order")
    func fieldCase() throws {
        let shown = [Self.tailscale, Self.cleanShot, Self.istat("weather"), Self.istat("network"), Self.cryptomator]
        let listed = try Self.listing(shown, present: shown)
        #expect(listed == [
            Self.tailscale, Self.cleanShot,
            Self.istat("sensors"), Self.istat("memory"), Self.istat("cpu"), Self.istat("network"), Self.istat("weather"),
            Self.cryptomator,
        ])
    }

    @Test("An item the inventory holds elsewhere gets no second tile")
    func presentElsewhereIsNotDuplicated() throws {
        let shown = [Self.istat("network"), Self.istat("weather")]
        let listed = try Self.listing(shown, present: shown + [Self.istat("cpu")])
        #expect(listed == [Self.istat("sensors"), Self.istat("memory"), Self.istat("network"), Self.istat("weather")])
    }

    @Test("Only the overflowed app is completed: other Visible apps and pills stay out")
    func onlyOverflowedApps() throws {
        let listed = try Self.listing([Self.istat("cpu")], present: [Self.istat("cpu")])
        #expect(!listed.contains(Self.onePassword))
        #expect(!listed.contains(Self.pill))
        #expect(listed.count == 5)
    }

    @Test("Hidden apps alone: nothing is added")
    func hiddenAppsUnchanged() throws {
        let shown = [Self.cleanShot, Self.tailscale]
        let completed = try ThawBarItems.completingOverflowedApps(shown.map(Self.item), visible: Self.visible, present: Set(shown)) { _ in false }
        #expect(Self.ids(completed) == shown)
    }

    @Test("An app whose titles are live text gets no stand-in")
    func volatileTitlesSkipped() throws {
        let amphetamine = "com.if.Amphetamine:Item-0"
        let completed = try ThawBarItems.completingOverflowedApps(
            [Self.item(amphetamine)],
            visible: [amphetamine, "com.if.Amphetamine:Item-1"],
            present: [amphetamine]
        ) { _ in true }
        #expect(completed.count == 1)
    }
}
