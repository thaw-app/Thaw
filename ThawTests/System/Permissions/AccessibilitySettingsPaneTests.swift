//
//  AccessibilitySettingsPaneTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@MainActor
@Suite("Accessibility settings pane")
struct AccessibilitySettingsPaneTests {
    private static func version(_ major: Int, _ minor: Int) -> OperatingSystemVersion {
        OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: 0)
    }

    private static func label(_ text: SettingsText) -> String {
        switch text {
        case .privacyAndSecurity: "P"
        case .accessibilityList(.accessibility): "A"
        case .accessibilityList(.protectionOverride): "O"
        case .overrideProtections: "B"
        case .allowOverride: "W"
        case .controlEntireMac: "E"
        }
    }

    @Test("macOS 27.3 moves the grant to System & App Protection Override")
    func paneByVersion() {
        #expect(AccessibilitySettingsPane.current(on: Self.version(27, 2)) == .accessibility)
        #expect(AccessibilitySettingsPane.current(on: Self.version(27, 3)) == .protectionOverride)
        #expect(AccessibilitySettingsPane.current(on: Self.version(28, 0)) == .protectionOverride)
    }

    @Test("Asking shows a prompt only before macOS 27.3")
    func promptByVersion() {
        #expect(AccessibilitySettingsPane.current(on: Self.version(27, 2)).showsPrompt)
        #expect(!AccessibilitySettingsPane.current(on: Self.version(27, 3)).showsPrompt)
    }

    @Test("The hints use System Settings' own words")
    func hints() {
        let arrow = Constants.menuArrow
        #expect(AccessibilitySettingsPane.declinedHint(on: .accessibility, appName: "Thaw", text: Self.label) == "Turn on Thaw in P \(arrow) A.")
        #expect(
            AccessibilitySettingsPane.declinedHint(on: .protectionOverride, appName: "Thaw", text: Self.label)
                == "In P \(arrow) O, click +, choose Thaw, then B. In macOS's warning, click OK on each item, then W. Thaw uses this only for your menu bar."
        )
        #expect(
            AccessibilitySettingsPane.limitedHint(appName: "Thaw", text: Self.label)
                == "Thaw can control only some apps. In P \(arrow) O, click ⓘ next to Thaw and turn on E."
        )
    }

    @Test("System Settings' words never show as an empty string or a raw key")
    func systemWords() {
        let texts: [SettingsText] = [
            .privacyAndSecurity, .accessibilityList(.accessibility), .accessibilityList(.protectionOverride),
            .overrideProtections, .allowOverride, .controlEntireMac,
        ]
        for text in texts {
            let word = text.systemSettings
            #expect(!word.isEmpty)
            #expect(word.range(of: "^([A-Z_]+|CFBundle[A-Za-z]+)$", options: .regularExpression) == nil, "\(word) is a lookup key")
        }
    }
}
