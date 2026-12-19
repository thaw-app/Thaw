//
//  ThawBarFallbackNoticeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation
import SwiftUI
import Testing
@testable import Thaw

/// What the Thaw Bar page says about where hidden items appear, and why the bar opened without its setting.
@MainActor
@Suite("Thaw Bar page: where hidden items appear", .serialized, .scratchDefaults)
struct ThawBarFallbackNoticeTests {
    private typealias Notice = ThawBarFallbackNotice
    private static let app = Constants.displayName

    private let calendar = Calendar(identifier: .gregorian)
    private var tenFortyTwo: Date {
        calendar.date(from: DateComponents(year: 2026, month: 5, day: 8, hour: 10, minute: 42)) ?? .distantPast
    }

    private func notice(_ reason: ThawBarReason, settingIsOn: Bool = false, simpleMode: Bool = false) -> Notice.Content? {
        Notice.content(
            for: ThawBarFallback(displayID: 1, reason: reason, date: tenFortyTwo),
            settingIsOn: settingIsOn,
            simpleMode: simpleMode,
            now: tenFortyTwo + 60,
            calendar: calendar
        )
    }

    private var time: String {
        Notice.time(of: tenFortyTwo, now: tenFortyTwo, calendar: calendar)
    }

    @Test("Each fallback says why, with the time, and points at the setting behind it")
    func reasons() throws {
        let notch = try #require(notice(.notchOverflow))
        #expect(String(localized: notch.message)
            == "Hidden items didn't fit beside the notch at \(time), so \(Self.app) showed them in the \(Self.app) Bar.")
        #expect(notch.action == .notchSetting)

        let crowded = try #require(notice(.itemsDontFit))
        #expect(String(localized: crowded.message)
            == "Hidden items didn't fit in the menu bar at \(time), so \(Self.app) showed them in the \(Self.app) Bar.")
        #expect(crowded.action == .layout)

        let full = try #require(notice(.systemOverflow))
        #expect(String(localized: full.message) == "The menu bar was full at \(time), so \(Self.app) showed hidden items in the \(Self.app) Bar.")
        #expect(full.action == .spacing)
    }

    @Test("Nothing to explain while the setting opens the bar, before any fallback, or for the setting's own open")
    func noNotice() {
        #expect(notice(.itemsDontFit, settingIsOn: true) == nil)
        #expect(Notice.content(for: nil, settingIsOn: false, simpleMode: false) == nil)
        #expect(notice(.setting) == nil)
    }

    @Test("Simple Mode has no notch switch to point at, and keeps the other ways")
    func simpleMode() {
        #expect(notice(.notchOverflow, simpleMode: true)?.action == nil)
        #expect(notice(.itemsDontFit, simpleMode: true)?.action == .layout)
    }

    @Test("A fallback from an earlier day gives its weekday with the time")
    func earlierDay() {
        let today = Notice.time(of: tenFortyTwo, now: tenFortyTwo + 3600, calendar: calendar)
        let yesterday = Notice.time(of: tenFortyTwo, now: tenFortyTwo + 86400, calendar: calendar)
        #expect(today == tenFortyTwo.formatted(date: .omitted, time: .shortened))
        #expect(yesterday.contains(tenFortyTwo.formatted(.dateTime.weekday(.abbreviated))))
    }

    @Test("The buttons go to the notch switch, to Layout and to the menu bar's spacing")
    func actions() {
        let navigation = AppNavigationState()
        Notice.Action.notchSetting.perform(navigationState: navigation)
        #expect(navigation.settingsNavigationIdentifier == .thawBar)
        #expect(navigation.requestedSettingsRow == "general.useThawBarOnNotchOverflow")

        Notice.Action.spacing.perform(navigationState: navigation)
        #expect(navigation.settingsNavigationIdentifier == .displays)
        #expect(navigation.requestedSettingsRow == "displays.itemSpacing")

        Notice.Action.layout.perform(navigationState: navigation)
        #expect(navigation.settingsNavigationIdentifier == .menuBarLayout)
    }

    @Test("The drawn notice shows its reason")
    func drawnNotice() async throws {
        let content = try #require(notice(.itemsDontFit))
        let page = OffscreenRender(settingsPage: Notice(content: content), appState: AppState(), size: CGSize(width: 560, height: 160))
        let texts = await page.texts(once: "didn't fit")
        #expect(texts.contains { $0.contains(String(localized: content.message)) })
    }

    /// The display's setting, in a class so the binding can change it.
    private final class Setting {
        var usesThawBar = false
    }

    @Test("The cards set where hidden items appear, and VoiceOver picks them as a radio group")
    func placementCards() async throws {
        let setting = Setting()
        let picker = ThawBarPlacementPicker(usesThawBar: Binding { setting.usesThawBar } set: { setting.usesThawBar = $0 })
        let page = OffscreenRender(settingsPage: picker, appState: AppState(), size: CGSize(width: 320, height: 120))
        let barCard = "In the \(Self.app) Bar"
        await page.settle { !page.elements(role: .radioButton, label: barCard).isEmpty }
        let card = try #require(page.elements(role: .radioButton, label: barCard).first)
        OffscreenAccessibility.press(card)
        #expect(setting.usesThawBar)
        #expect(!page.elements(role: .radioButton, label: "In the menu bar").isEmpty)
    }
}
