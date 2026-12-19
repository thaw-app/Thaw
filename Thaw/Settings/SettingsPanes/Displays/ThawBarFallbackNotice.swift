//
//  ThawBarFallbackNotice.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Says why the Thaw Bar opened on a display whose setting shows hidden items in the menu bar,
/// the last time it did this session, with a way to the setting behind it where there is one.
struct ThawBarFallbackNotice: View {
    @Environment(AppState.self) private var appState
    let content: Content

    struct Content {
        var message: LocalizedStringResource
        var action: Action?
    }

    enum Action {
        /// The notch switch, under the notice.
        case notchSetting
        /// Layout, to move items out of Hidden.
        case layout
        /// The menu bar's item spacing, on Displays.
        case spacing

        var title: LocalizedStringResource {
            switch self {
            case .notchSetting: "Show Notch Setting"
            case .layout: "Open Layout"
            case .spacing: "Open Item Spacing"
            }
        }

        func perform(navigationState: AppNavigationState) {
            switch self {
            case .notchSetting:
                SettingsSearchNavigation.showSetting("general.useThawBarOnNotchOverflow", navigationState: navigationState)
            case .layout:
                SettingsSearchNavigation.selectSidebarPane(.menuBarLayout, navigationState: navigationState)
            case .spacing:
                SettingsSearchNavigation.showSetting("displays.itemSpacing", navigationState: navigationState)
            }
        }
    }

    var body: some View {
        SettingsWarningPill(
            title: "Why the \(Constants.displayName) Bar opened",
            message: content.message,
            systemImage: "info.circle.fill",
            tint: .blue,
            actionTitle: content.action?.title,
            action: content.action.map { action in { action.perform(navigationState: appState.navigationState) } }
        )
    }

    /// The notice for a display, or nil when its setting opens the bar anyway or nothing fell back there.
    /// Simple Mode has no notch switch to point at.
    static func content(
        for fallback: ThawBarFallback?,
        settingIsOn: Bool,
        simpleMode: Bool,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Content? {
        guard !settingIsOn, let fallback else { return nil }
        let time = Self.time(of: fallback.date, now: now, calendar: calendar)
        let app = Constants.displayName
        return switch fallback.reason {
        case .setting:
            nil
        case .notchOverflow:
            Content(
                message: "Hidden items didn't fit beside the notch at \(time), so \(app) showed them in the \(app) Bar.",
                action: simpleMode ? nil : .notchSetting
            )
        case .itemsDontFit:
            Content(
                message: "Hidden items didn't fit in the menu bar at \(time), so \(app) showed them in the \(app) Bar.",
                action: .layout
            )
        case .systemOverflow:
            Content(
                message: "The menu bar was full at \(time), so \(app) showed hidden items in the \(app) Bar.",
                action: .spacing
            )
        }
    }

    /// The time alone on the day it happened, with the weekday after that, so it still reads after "at".
    static func time(of date: Date, now: Date, calendar: Calendar) -> String {
        calendar.isDate(date, inSameDayAs: now)
            ? date.formatted(date: .omitted, time: .shortened)
            : date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
    }
}
