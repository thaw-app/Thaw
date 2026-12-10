//
//  AppearanceSettings.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Foundation
import Observation

/// Model for the Appearance page's settings that live outside the menu bar look.
@MainActor
@Observable
final class AppearanceSettings: SettingsPageModel {
    /// Whether every display's corners are drawn rounded, like a MacBook's
    /// top corners, with screenCornerRadius.
    var roundScreenCorners = Defaults.DefaultValue.roundScreenCorners {
        didSet {
            guard oldValue != roundScreenCorners else { return }
            Defaults.set(roundScreenCorners, forKey: .roundScreenCorners)
        }
    }

    var screenCornerRadius = Defaults.DefaultValue.screenCornerRadius {
        didSet {
            guard oldValue != screenCornerRadius else { return }
            Defaults.set(screenCornerRadius, forKey: .screenCornerRadius)
        }
    }

    /// Whether the menu bar look is drawn on the built-in display only, so
    /// other displays keep the standard menu bar.
    var showLookOnBuiltInDisplayOnly = Defaults.DefaultValue.showLookOnBuiltInDisplayOnly {
        didSet {
            guard oldValue != showLookOnBuiltInDisplayOnly else { return }
            Defaults.set(showLookOnBuiltInDisplayOnly, forKey: .showLookOnBuiltInDisplayOnly)
            lookDisplaysChanged.send()
        }
    }

    /// Fires when showLookOnBuiltInDisplayOnly changes which displays show the look.
    @ObservationIgnored let lookDisplaysChanged = PassthroughSubject<Void, Never>()

    func performSetup() {
        loadInitialState()
    }

    func loadInitialState() {
        Defaults.ifPresent(key: .roundScreenCorners, assign: &roundScreenCorners)
        Defaults.ifPresent(key: .screenCornerRadius, assign: &screenCornerRadius)
        Defaults.ifPresent(key: .showLookOnBuiltInDisplayOnly, assign: &showLookOnBuiltInDisplayOnly)
    }
}
