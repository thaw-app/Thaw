//
//  SettingsURIHandler+Approval.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension SettingsURIHandler {
    static func getWhitelist() -> [String] {
        return Defaults.stringArray(forKey: .settingsURIWhitelist) ?? []
    }

    static func isEnabled() -> Bool {
        return Defaults.bool(forKey: .settingsURIEnabled)
    }
}
