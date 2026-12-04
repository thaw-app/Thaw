//
//  AXProviderConfiguration+Thaw.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

// The whole app reads the menu bar through it, as it did when this code was part of the app.
@_exported import ThawAXProvider

extension AXProviderConfiguration {
    /// The walk's settings as Thaw keeps them, read at each use so a test's Defaults store counts.
    nonisolated static var thaw: AXProviderConfiguration {
        var configuration = AXProviderConfiguration()
        configuration.subprocessEnabled = { Defaults.bool(forKey: .axEnumerationViaSubprocess) }
        configuration.sceneProbesEnabled = { Defaults.bool(forKey: .diagnosticRestrictionSceneProbes) }
        // The engine's own keys live wherever MenuBarEngineDefaults points, which may not be the standard defaults.
        configuration.savedOrder = { SavedSectionOrderDefaults.read(from: MenuBarEngineDefaults.store) }
        configuration.formerHosts = { UnseenMenuBarHosts.formerHosts(in: MenuBarEngineDefaults.store) }
        configuration.menuBarHeight = { NSScreen.tallestCachedMenuBarHeight }
        configuration.shouldCompareFrame = { pid, identity in
            CaptureDiagnostics.shouldCompareFrame(ownerPID: pid, identity: identity)
        }
        return configuration
    }
}
