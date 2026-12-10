//
//  SeamDefaults.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Seam: the slice of Thaw's System/Defaults.swift the vendored engine reads, with the same
/// call shape and the same key raw values. Thaw's version pulls in SwiftUI and ThawUI.
nonisolated enum Defaults {
    /// Never `.standard`: inside this module `UserDefaults.standard` is shadowed to this very store
    /// (see PunktoEngineState.swift), and PunktoEngineState replaces it at start.
    static nonisolated(unsafe) var store = UserDefaults(suiteName: PunktoEngineState.fallbackSuiteName) ?? UserDefaults() {
        didSet {
            MenuBarEngineDefaults.store = store
            // A new suite starts with no registered defaults, as in Thaw.
            registerDefaults()
        }
    }

    static func object(forKey key: Key) -> Any? {
        _ = registered
        return store.object(forKey: key.rawValue)
    }

    static func string(forKey key: Key) -> String? {
        _ = registered
        return store.string(forKey: key.rawValue)
    }

    static func dictionary(forKey key: Key) -> [String: Any]? {
        _ = registered
        return store.dictionary(forKey: key.rawValue)
    }

    static func data(forKey key: Key) -> Data? {
        _ = registered
        return store.data(forKey: key.rawValue)
    }

    static func integer(forKey key: Key) -> Int {
        _ = registered
        return store.integer(forKey: key.rawValue)
    }

    static func bool(forKey key: Key) -> Bool {
        _ = registered
        return store.bool(forKey: key.rawValue)
    }

    static func set(_ value: Any?, forKey key: Key) { store.set(value, forKey: key.rawValue) }
    static func removeObject(forKey key: Key) { store.removeObject(forKey: key.rawValue) }

    /// The values Thaw registers for these keys, where one differs from an unset read. New items go
    /// to Visible, not Thaw's Hidden: Punkto's Hidden holds only the apps the user chose.
    static var defaultRegistrationValues: [Key: Any] {
        [
            .newItemsSection: "visible",
            .inputPauseThresholdMs: 50,
        ]
    }

    /// Layers the values under anything stored, so a stored value still wins.
    static func registerDefaults() {
        store.register(defaults: Dictionary(
            uniqueKeysWithValues: defaultRegistrationValues.map { ($0.key.rawValue, $0.value) }
        ))
    }

    private static let registered: Void = registerDefaults()

    enum Key: String {
        /// Never set by Punkto; the Clock bridge reads it as Thaw does, so it stays on.
        case disableNotificationCenterBridge
        case menuBarArrangementMode = "MenuBarArrangementMode"
        case enableExperimentalRevealSystemExtras = "EnableExperimentalRevealSystemExtras"
        case newItemsSection = "NewItemsSection"
        case newItemsPlacementData = "NewItemsPlacementData"
        case unresponsiveMenuBarItems = "UnresponsiveMenuBarItems"
        case cannotCompleteMenuBarItems = "CannotCompleteMenuBarItems"
        case strandedMenuBarItems = "StrandedMenuBarItems"
        case menuBarFailureLedgerVersion = "MenuBarFailureLedgerVersion"
        case debugSimulateNotch = "Thaw.debugSimulateNotch"
        case inputPauseThresholdMs
    }
}
