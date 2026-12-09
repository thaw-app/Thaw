//
//  AppLanguageTagTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import SwiftUI
import Testing
@testable import Thaw

/// App language picks the shipped localization an AppleLanguages override names.
@MainActor
@Suite("App language selection", .scratchDefaults)
struct AppLanguageTagTests {
    private let available = ["de", "en", "es", "pt-BR", "zh-Hans"]

    @Test("No override is System Default")
    func noOverride() {
        #expect(GeneralSettingsPane.languageTag(forOverride: nil, available: available) == GeneralSettingsPane.systemLanguageTag)
        #expect(GeneralSettingsPane.languageTag(forOverride: [], available: available) == GeneralSettingsPane.systemLanguageTag)
    }

    @Test(
        "An override maps onto a shipped localization",
        arguments: [("en", "en"), ("en-US", "en"), ("es-MX", "es"), ("pt-BR", "pt-BR"), ("zh-Hans", "zh-Hans")]
    )
    func mapsOverride(override: String, tag: String) {
        #expect(GeneralSettingsPane.languageTag(forOverride: [override], available: available) == tag)
    }

    @Test("A language Thaw doesn't ship is System Default")
    func unknownLanguage() {
        #expect(GeneralSettingsPane.languageTag(forOverride: ["fi-FI"], available: available) == GeneralSettingsPane.systemLanguageTag)
    }

    @Test("In the settings process Relaunch Now asks the app to relaunch")
    func relaunchAsksTheApp() async throws {
        var sent = [SettingsLinkMessage]()
        let remote = SettingsRemote { sent.append($0) }
        let render = OffscreenRender(
            LanguageRelaunchRow(remote: remote).frame(width: 600).environment(AppState()),
            size: CGSize(width: 600, height: 80)
        )
        await render.settle { !render.elements(role: .button, label: "Relaunch Now").isEmpty }
        try render.press("Relaunch Now")
        #expect(sent == [.command(name: ToolsLink.relaunch, payload: Data())])
    }
}
