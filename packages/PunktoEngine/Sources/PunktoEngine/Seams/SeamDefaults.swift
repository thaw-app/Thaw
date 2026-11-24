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
    static nonisolated(unsafe) var store = UserDefaults(suiteName: PunktoEngineState.fallbackSuiteName) ?? UserDefaults()

    static func object(forKey key: Key) -> Any? { store.object(forKey: key.rawValue) }
    static func string(forKey key: Key) -> String? { store.string(forKey: key.rawValue) }
    static func dictionary(forKey key: Key) -> [String: Any]? { store.dictionary(forKey: key.rawValue) }
    static func data(forKey key: Key) -> Data? { store.data(forKey: key.rawValue) }
    static func integer(forKey key: Key) -> Int { store.integer(forKey: key.rawValue) }
    static func bool(forKey key: Key) -> Bool { store.bool(forKey: key.rawValue) }
    static func set(_ value: Any?, forKey key: Key) { store.set(value, forKey: key.rawValue) }
    static func removeObject(forKey key: Key) { store.removeObject(forKey: key.rawValue) }

    enum Key: String {
        case menuBarArrangementMode = "MenuBarArrangementMode"
        case enableExperimentalRevealSystemExtras = "EnableExperimentalRevealSystemExtras"
        case newItemsSection = "NewItemsSection"
        case newItemsPlacementData = "NewItemsPlacementData"
        case unresponsiveMenuBarItems = "UnresponsiveMenuBarItems"
        case cannotCompleteMenuBarItems = "CannotCompleteMenuBarItems"
        case strandedMenuBarItems = "StrandedMenuBarItems"
        case menuBarFailureLedgerVersion = "MenuBarFailureLedgerVersion"
        case debugSimulateNotch = "Thaw.debugSimulateNotch"
        case useLCSSectionOrderPlanner
        case inputPauseThresholdMs
        case useNativeAlwaysHide
    }
}
