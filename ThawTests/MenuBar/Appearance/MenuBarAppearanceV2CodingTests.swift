//
//  MenuBarAppearanceV2CodingTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@Suite("The saved format of a menu bar look")
struct MenuBarAppearanceV2CodingTests {
    private func object(_ value: some Encodable) throws -> NSDictionary {
        try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? NSDictionary)
    }

    @Test("A look is saved under the same keys with the same values")
    func encodedKeysAndValues() throws {
        var look = MenuBarAppearanceConfigurationV2.defaultConfiguration
        look.lightModeConfiguration.borderWidth = 2
        look.darkModeConfiguration.borderWidth = 3
        look.staticConfiguration.borderWidth = 4
        look.shapeKind = .split
        look.fullShapeInfo.leadingEndCap = .square
        look.splitShapeInfo.leading.trailingEndCap = .square
        look.notchShapeInfo.trailing.leadingEndCap = .square
        look.isInset = false
        look.leftMargin = 5
        look.rightMargin = 6
        look.notchMargin = 7
        look.isDynamic = true
        look.thawBarAppearance.overridesMenuBar.toggle()
        look.showsOnlyWhenWindowTouches = true

        let expected: NSDictionary = try [
            "lightModeConfiguration": object(look.lightModeConfiguration),
            "darkModeConfiguration": object(look.darkModeConfiguration),
            "staticConfiguration": object(look.staticConfiguration),
            "shapeKind": 2,
            "fullShapeInfo": object(look.fullShapeInfo),
            "splitShapeInfo": object(look.splitShapeInfo),
            "notchShapeInfo": object(look.notchShapeInfo),
            "isInset": false,
            "leftMargin": 5,
            "rightMargin": 6,
            "notchMargin": 7,
            "isDynamic": true,
            "thawBarAppearance": object(look.thawBarAppearance),
            "showsOnlyWhenWindowTouches": true,
        ]
        #expect(try object(look) == expected)
    }
}
