//
//  Defaults+Save.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

nonisolated extension Defaults {
    /// Stores value under key, unless it is the oldValue a didSet was given. Value must be one UserDefaults can hold.
    static func save<Value: Equatable>(_ value: Value, replacing oldValue: Value, for key: Key) {
        guard oldValue != value else { return }
        set(value, forKey: key)
    }
}
