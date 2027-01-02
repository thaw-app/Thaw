//
//  RecordingPresentation.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
@testable import Thaw

/// Stands in for the app's session with the menu bar agent: records each request and answers with accepts.
@MainActor
final class RecordingPresentation: MenuBarPresentationControlling {
    var isSupported = true
    var accepts = true
    var calls: [String] = []

    private func record(_ call: String) -> Bool {
        calls.append(call)
        return accepts
    }

    func revealSystemMenuBar() async -> Bool {
        record("reveal")
    }

    func setSystemMenuBarHidden(_ hidden: Bool) async -> Bool {
        record("hidden \(hidden)")
    }

    func setSystemMenuBarAutoShowEnabled(_ enabled: Bool) async -> Bool {
        record("autoShow \(enabled)")
    }

    func setSystemMenuBarHidden(_ hidden: Bool, spaceID: UInt64) async -> Bool {
        record("hidden \(hidden) in \(spaceID)")
    }

    func setSystemMenuBarAutoShowDisabled(_ disabled: Bool, spaceID: UInt64) async -> Bool {
        record("autoShowDisabled \(disabled) in \(spaceID)")
    }

    func setSystemMenuBarAutohideHeight(_ height: Double, spaceID: UInt64) async -> Bool {
        record("height \(height) in \(spaceID)")
    }

    func clearSystemMenuBarOverrides(forSpace spaceID: UInt64) async -> Bool {
        record("clear \(spaceID)")
    }

    func setFullScreenAppearanceOnUserSpace(_ enabled: Bool) async -> Bool {
        record("fullScreen \(enabled)")
    }
}
