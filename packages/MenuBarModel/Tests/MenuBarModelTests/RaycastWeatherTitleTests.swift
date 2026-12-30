//
//  RaycastWeatherTitleTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import MenuBarModel
import Testing

/// Raycast's weather item has no stable identifier, and its title is the current temperature.
/// Each new reading must keep the same identity, without collapsing Raycast's other items.
@Suite("Raycast weather titles")
struct RaycastWeatherTitleTests {
    private static let bundle = "com.raycast.macos"

    private static func identifier(_ title: String) -> String {
        MenuBarItemTag.canonicalPersistentIdentifier("\(bundle):\(title)")
    }

    @Test("Successive temperatures keep one saved identity")
    func temperaturesShareOneIdentity() {
        #expect(Self.identifier(" 25℉") == Self.identifier(" 26℉"))
        #expect(Self.identifier("25℉") == Self.identifier("29℉"))
        #expect(Self.identifier(" -3℃") == Self.identifier("12°C"))
        #expect(Self.identifier("72°F") == Self.identifier("68°"))
    }

    @Test("Saved temperature entries collapse to the one weather item")
    func savedTemperaturesCollapse() {
        #expect(MenuBarItemTag.canonicalPersistentIdentifiers([
            "\(Self.bundle): 25℉",
            "\(Self.bundle): 26℉",
            "\(Self.bundle): 29℉",
            "\(Self.bundle):calendar-events",
        ]) == [
            "\(Self.bundle):Weather",
            "\(Self.bundle):calendar-events",
        ])
    }

    @Test("Raycast titles that are not a temperature stay distinct")
    func otherRaycastTitlesStayPut() {
        #expect(Self.identifier("calendar-events") == "\(Self.bundle):calendar-events")
        #expect(Self.identifier("Standup • in 52m") == "\(Self.bundle):Standup • in 52m")
        #expect(Self.identifier("Item-0") == "\(Self.bundle):Item-0")
        #expect(Self.identifier("25") == "\(Self.bundle):25")
        #expect(Self.identifier("45%") == "\(Self.bundle):45%")
        #expect(MenuBarItemTag(namespace: .string(Self.bundle), title: "Item-0").canonicalTitle == "Item-0")
        #expect(MenuBarItemTag(namespace: .string(Self.bundle), title: " 25℉").canonicalTitle == "Weather")
        #expect(MenuBarItemTag(namespace: .string(Self.bundle), title: " 26℉").tagIdentifier
            == MenuBarItemTag(namespace: .string(Self.bundle), title: " 25℉").tagIdentifier)
    }

    @Test("The weather rule does not treat every Raycast title as volatile")
    func raycastIsNotWhollyVolatile() {
        #expect(!MenuBarItemTag.hasVolatileTitles(Self.bundle))
        #expect(MenuBarItemTag.hasCanonicalizableTitles(Self.bundle))
    }

    @Test("Another app's temperature title is left alone")
    func otherAppsAreUntouched() {
        #expect(MenuBarItemTag.canonicalPersistentIdentifier("com.example.weather: 25℉") == "com.example.weather: 25℉")
    }
}
