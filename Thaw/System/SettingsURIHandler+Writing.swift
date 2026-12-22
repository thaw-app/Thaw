//
//  SettingsURIHandler+Writing.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension SettingsURIHandler {
    /// Handles "thaw://set?key=X&value=Y&type=bool" URLs.
    /// Returns true if setting was changed successfully.
    static func handleSet(key: String, value: String, sender: String?, displayUUID: String? = nil) -> Bool {
        let key = canonicalKey(key)
        diagLog.debug("Settings URI: set request - key=\(key), value=\(value), sender=\(sender ?? "unknown"), display=\(displayUUID ?? "none")")

        guard isValidSettingsKey(key) else {
            diagLog.warning("Settings URI: Invalid key '\(key)'")
            return false
        }

        if perDisplayKeys.contains(key) {
            return handlePerDisplaySet(key: key, value: value, displayUUID: displayUUID)
        }

        guard let entry = keyTable[key] else {
            diagLog.error("Settings URI: No mapping for key '\(key)'")
            return false
        }

        guard entry.isWritable else {
            diagLog.warning("Settings URI: Key '\(key)' is read-only")
            return false
        }

        switch entry.kind {
        case .boolean:
            guard let boolValue = parseBool(value) else {
                diagLog.warning("Settings URI: Invalid boolean value '\(value)'")
                return false
            }

            guard applyBooleanSetting(boolValue, key: key, entry: entry) else { return false }

            diagLog.info("Settings URI: Set \(key) = \(boolValue)")

            return true

        case .double:
            return handleDoubleSet(key: key, value: value, entry: entry)

        case .enumeration:
            return key == "settingsAppearance" ? handleAppearanceSet(value) : handleEnumSet(key: key, value: value, entry: entry)

        case .integer, .string:
            // No global integer or string setting is published yet.
            diagLog.warning("Settings URI: Key '\(key)' has an unsupported kind")
            return false
        }
    }

    /// Handles setting a double/numeric value with range validation.
    private static func handleDoubleSet(key: String, value: String, entry: SettingURIEntry) -> Bool {
        guard let doubleValue = parseDouble(value) else {
            diagLog.warning("Settings URI: Invalid double value '\(value)' for \(key)")
            return false
        }

        // Reject non-finite values (NaN, Infinity)
        guard doubleValue.isFinite else {
            diagLog.warning("Settings URI: Non-finite value '\(value)' not allowed for \(key)")
            return false
        }

        guard case let .double(minVal, maxVal) = entry.kind else {
            return false
        }

        let clampedValue = Swift.max(minVal, Swift.min(doubleValue, maxVal))

        if clampedValue != doubleValue {
            diagLog.debug("Settings URI: Clamped \(key) from \(doubleValue) to \(clampedValue) (range: \(minVal)-\(maxVal))")
        }

        Defaults.set(clampedValue, forKey: entry.defaultsKey)

        postSettingsDidChangeNotification(key: key, doubleValue: clampedValue)

        diagLog.info("Settings URI: Set \(key) = \(clampedValue)")

        return true
    }

    private static func handleEnumSet(key: String, value: String, entry: SettingURIEntry) -> Bool {
        guard key == "rehideStrategy", let strategy = RehideStrategy.fromString(value) else {
            diagLog.warning("Settings URI: Invalid rehideStrategy value '\(value)'. Valid: smart (0), timed (1), focusedApp/focused_app (2)")
            return false
        }

        Defaults.set(strategy.rawValue, forKey: entry.defaultsKey)
        postSettingsDidChangeNotification(key: key, rawEnumValue: strategy.rawValue)
        diagLog.info("Settings URI: Set \(key) = \(strategy) (\(strategy.rawValue))")
        return true
    }

    /// Set and toggle share scope validation: nonempty UUIDs must name known displays; omitted UUIDs use the key's default scope.
    private static func resolvePerDisplayScope(key: String, displayUUID: String?) -> PerDisplayScope? {
        if let uuid = displayUUID, !uuid.isEmpty {
            guard UUID(uuidString: uuid) != nil else {
                diagLog.warning("Settings URI: Invalid display UUID format '\(uuid)'")
                return nil
            }
            // Connected displays and displays with a persisted config both count.
            guard getDisplayConfiguration(forUUID: uuid) != nil else {
                diagLog.warning("Settings URI: Unknown display UUID '\(uuid)'")
                return nil
            }
            return .specificDisplay(uuid: uuid)
        }

        return PerDisplayURIKeys.key(key)?.defaultScope
    }

    /// Validates the value against the key's entry and forwards it to the display settings.
    static func handlePerDisplaySet(key: String, value: String, displayUUID: String?) -> Bool {
        guard let entry = PerDisplayURIKeys.key(key), let scope = resolvePerDisplayScope(key: key, displayUUID: displayUUID) else {
            return false
        }

        switch entry.kind {
        case .flag:
            guard let boolValue = parseBool(value) else {
                diagLog.warning("Settings URI: Invalid boolean value '\(value)' for \(key)")
                return false
            }
            postPerDisplaySettingsDidChangeNotification(key: key, value: boolValue, scope: scope)
        case let .value(accept, _, validValues):
            guard let forwarded = accept(value) else {
                diagLog.warning("Settings URI: Invalid \(key) value '\(value)'\(validValues.map { ". Valid: \($0)" } ?? "")")
                return false
            }
            postPerDisplaySettingsDidChangeNotification(key: key, stringValue: forwarded, scope: scope)
        }
        diagLog.info("Settings URI: Set \(key) = \(value) on \(scope.logDescription)")
        return true
    }

    /// Handles "thaw://toggle?key=X" URLs.
    /// Returns true if setting was toggled successfully.
    static func handleToggle(key: String, sender: String?, displayUUID: String? = nil) -> Bool {
        let key = canonicalKey(key)
        diagLog.debug("Settings URI: toggle request - key=\(key), sender=\(sender ?? "unknown"), display=\(displayUUID ?? "none")")

        guard isValidSettingsKey(key) else {
            diagLog.warning("Settings URI: Invalid key '\(key)'")
            return false
        }

        if perDisplayKeys.contains(key) {
            return handlePerDisplayToggle(key: key, displayUUID: displayUUID)
        }

        guard let entry = keyTable[key], entry.isBoolean else {
            diagLog.warning("Settings URI: Cannot toggle non-boolean key '\(key)'. Use set action instead.")
            return false
        }

        guard entry.isWritable else {
            diagLog.warning("Settings URI: Key '\(key)' is read-only")
            return false
        }

        let currentValue = effectiveBool(for: entry)
        let newValue = !currentValue

        guard applyBooleanSetting(newValue, key: key, entry: entry) else { return false }

        diagLog.info("Settings URI: Toggled \(key) from \(currentValue) to \(newValue)")

        return true
    }

    /// Handles toggling a per-display configuration value.
    /// Supports the Boolean per-display keys.
    private static func handlePerDisplayToggle(key: String, displayUUID: String?) -> Bool {
        guard PerDisplayURIKeys.key(key)?.isFlag == true else {
            diagLog.warning("Settings URI: Toggle not supported for '\(key)'")
            return false
        }

        guard let scope = resolvePerDisplayScope(key: key, displayUUID: displayUUID) else {
            return false
        }

        postPerDisplaySettingsDidChangeNotification(key: key, toggle: true, scope: scope)
        diagLog.info("Settings URI: Toggled \(key) on \(scope.logDescription)")
        return true
    }

    /// Posts a notification that a setting was changed externally via Settings URI.
    static func postSettingsDidChangeNotification(key: String, value: Bool) {
        postSettingsDidChangeNotification(key: key, field: "value", value)
    }

    private static func postSettingsDidChangeNotification(key: String, doubleValue: Double) {
        postSettingsDidChangeNotification(key: key, field: "doubleValue", doubleValue)
    }

    static func postSettingsDidChangeNotification(key: String, rawEnumValue: Int) {
        postSettingsDidChangeNotification(key: key, field: "rawEnumValue", rawEnumValue)
    }

    private static func postSettingsDidChangeNotification(key: String, field: String, _ value: Any) {
        settingsChangeNotificationCenter.post(
            name: .settingsDidChangeViaURI,
            object: nil,
            userInfo: [
                "key": key,
                field: value,
            ]
        )
    }

    static func postPerDisplaySettingsDidChangeNotification(
        key: String,
        value: Bool? = nil,
        stringValue: String? = nil,
        toggle: Bool = false,
        scope: PerDisplayScope
    ) {
        var userInfo: [String: Any] = [
            "key": key,
            "scope": scope.rawValue,
        ]
        if let value {
            userInfo["value"] = value
        }
        if let stringValue {
            userInfo["stringValue"] = stringValue
        }
        if toggle {
            userInfo["toggle"] = true
        }

        settingsChangeNotificationCenter.post(
            name: .perDisplaySettingsDidChangeViaURI,
            object: nil,
            userInfo: userInfo
        )
    }

    /// Scope for per-display setting application.
    enum PerDisplayScope: Equatable {
        case activeDisplay
        case allEnabledDisplays
        case allNonThawBarDisplays
        case specificDisplay(uuid: String)

        /// String representation for notification userInfo
        var rawValue: String {
            switch self {
            case .activeDisplay: return "active"
            case .allEnabledDisplays: return "allEnabled"
            case .allNonThawBarDisplays: return "allNonThawBar"
            case let .specificDisplay(uuid): return "specific:\(uuid)"
            }
        }

        /// Human-readable scope for log messages.
        var logDescription: String {
            switch self {
            case .activeDisplay: return "active display"
            case .allEnabledDisplays: return "all enabled displays"
            case .allNonThawBarDisplays: return "all non-ThawBar displays"
            case let .specificDisplay(uuid): return "display \(uuid)"
            }
        }
    }
}
