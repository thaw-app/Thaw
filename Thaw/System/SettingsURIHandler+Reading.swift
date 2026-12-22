//
//  SettingsURIHandler+Reading.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

extension SettingsURIHandler {
    /// Handles "thaw://get?key=X&callback=Y" URLs.
    /// Returns settings values via callback URL or distributed notification.
    static func handleGet(
        key: String?,
        displayUUID: String?,
        callback: String?,
        broadcast: Bool,
        requestId: String?,
        recipient: SettingsURISender?
    ) -> Bool {
        let responseId = requestId ?? UUID().uuidString

        guard callback != nil || broadcast else {
            diagLog.warning("Settings URI Get: No response mechanism provided - provide callback=<url> or broadcast=true")
            return false
        }

        let response: [String: Any] = if let singleKey = key {
            handleSingleKeyGet(key: singleKey, displayUUID: displayUUID, requestId: responseId)
        } else {
            createErrorResponse(requestId: responseId, error: "No key specified", details: "Provide key=<name>")
        }

        if let callbackURL = callback {
            // Send full settings data directly to the requesting app.
            return sendCallbackResponse(response: response, callback: callbackURL, recipient: recipient)
        } else if broadcast {
            // Broadcast acknowledgments only to avoid exposing settings data to other listeners.
            let ackResponse: [String: Any] = [
                "requestId": responseId,
                "status": "ack",
                "message": "Use callback URL to receive full settings data",
            ]
            return sendBroadcastResponse(response: ackResponse)
        }

        return false
    }

    private static func handleSingleKeyGet(key: String, displayUUID: String?, requestId: String) -> [String: Any] {
        let key = canonicalKey(key)
        switch key {
        case "all":
            return getAllSettings(requestId: requestId)
        case "displays":
            return getAllDisplays(requestId: requestId)
        case "display":
            if let uuid = displayUUID {
                return getSpecificDisplay(uuid: uuid, requestId: requestId)
            } else {
                return createErrorResponse(requestId: requestId, error: "Display UUID required", details: "Provide display=<uuid> when key=display")
            }
        case "version":
            let shortVersion = Bundle.main.versionString ?? "unknown"
            let buildVersion = Bundle.main.buildString ?? "unknown"
            return [
                "requestId": requestId,
                "status": "success",
                "key": "version",
                "data": [
                    "value": shortVersion,
                    "build": buildVersion,
                    "type": "string",
                ],
            ]
        default:
            if let value = getSettingValue(key: key, displayUUID: displayUUID) {
                return [
                    "requestId": requestId,
                    "status": "success",
                    "key": key,
                    "data": value,
                ]
            } else {
                return createErrorResponse(requestId: requestId, error: "Setting not found or invalid key", details: "Key: \(key)")
            }
        }
    }

    /// Gets a single setting value with metadata.
    private static func getSettingValue(key: String, displayUUID: String?) -> [String: Any]? {
        if let perDisplay = PerDisplayURIKeys.key(key) {
            // An unknown display UUID has no configuration to read.
            return getDisplayConfiguration(forUUID: displayUUID).map(perDisplay.reading)
        }

        guard let entry = keyTable[key] else { return nil }

        switch entry.kind {
        case .boolean:
            return [
                "value": effectiveBool(for: entry),
                "type": "boolean",
            ]

        case let .double(min, max):
            return [
                "value": effectiveDouble(for: entry),
                "type": "double",
                "range": ["min": min, "max": max],
            ]

        case .enumeration:
            let rawValue = (Defaults.object(forKey: entry.defaultsKey) as? Int) ?? 0

            if key == "rehideStrategy", let strategy = RehideStrategy(rawValue: rawValue) {
                return [
                    "value": String(describing: strategy),
                    "rawValue": rawValue,
                    "type": "enum",
                    "validValues": ["smart": 0, "timed": 1, "focusedApp": 2],
                ]
            }

            return key == "settingsAppearance" ? SettingsAppearance.stored().uriValue : [
                "rawValue": rawValue,
                "type": "enum",
            ]

        case .integer, .string:
            return nil
        }
    }

    /// Gets all settings including per-display configurations.
    private static func getAllSettings(requestId: String) -> [String: Any] {
        var globalSettings: [String: [String: Any]] = [:]

        for key in supportedBooleanKeys where !perDisplayKeys.contains(key) {
            if let value = getSettingValue(key: key, displayUUID: nil) {
                globalSettings[key] = value
            }
        }

        for key in doubleKeys {
            if let value = getSettingValue(key: key, displayUUID: nil) {
                globalSettings[key] = value
            }
        }

        for key in enumKeys {
            if let value = getSettingValue(key: key, displayUUID: nil) {
                globalSettings[key] = value
            }
        }

        var displaysData: [String: [String: Any]] = [:]
        for screen in NSScreen.managedScreens {
            guard let uuid = Bridging.getDisplayUUIDString(for: screen.displayID) else { continue }
            displaysData[uuid] = getDisplayInfo(screen: screen, uuid: uuid)
        }

        let shortVersion = Bundle.main.versionString ?? "unknown"
        let buildVersion = Bundle.main.buildString ?? "unknown"

        return [
            "requestId": requestId,
            "status": "success",
            "data": [
                "appVersion": [
                    "value": shortVersion,
                    "build": buildVersion,
                ],
                "global": globalSettings,
                "displays": displaysData,
            ],
        ]
    }

    /// Gets the display configuration for a specific UUID, or the active display if nil.
    /// Returns nil if a specific UUID is provided but doesn't match any connected or persisted display.
    static func getDisplayConfiguration(forUUID uuid: String?) -> DisplayThawBarConfiguration? {
        let configurations = Defaults.data(forKey: .displayThawBarConfigurations)
            .flatMap { try? JSONDecoder().decode([String: DisplayThawBarConfiguration].self, from: $0) }
            ?? [:]
        let globalConfiguration = Defaults.data(forKey: .globalDisplayConfiguration)
            .flatMap { try? JSONDecoder().decode(DisplayThawBarConfiguration.self, from: $0) }
            ?? .defaultConfiguration

        if let uuid {
            let connectedUUIDs = NSScreen.managedScreens.compactMap { Bridging.getDisplayUUIDString(for: $0.displayID) }
            let isConnected = connectedUUIDs.contains(uuid)
            let hasPersisted = configurations[uuid] != nil

            guard isConnected || hasPersisted else {
                return nil
            }
            return configurations[uuid] ?? globalConfiguration
        }

        guard let activeDisplayID = Bridging.getActiveMenuBarDisplayID(),
              let activeUUID = Bridging.getDisplayUUIDString(for: activeDisplayID)
        else {
            return globalConfiguration
        }
        return configurations[activeUUID] ?? globalConfiguration
    }

    private static func getDisplayInfo(screen: NSScreen, uuid: String) -> [String: Any] {
        let config = getDisplayConfiguration(forUUID: uuid) ?? .defaultConfiguration

        let displayID = screen.displayID
        let isConnected = CGDisplayIsActive(displayID) != 0

        return [
            "name": screen.localizedName,
            "isConnected": isConnected,
            "isPrimary": screen == NSScreen.main,
            "hasNotch": screen.hasNotch,
            "resolution": "\(Int(screen.frame.width))x\(Int(screen.frame.height))",
        ].merging(PerDisplayURIKeys.values(of: config)) { _, value in value }
    }

    private static func getAllDisplays(requestId: String) -> [String: Any] {
        var displays: [[String: Any]] = []

        for screen in NSScreen.managedScreens {
            guard let uuid = Bridging.getDisplayUUIDString(for: screen.displayID) else { continue }
            var info = getDisplayInfo(screen: screen, uuid: uuid)
            info["uuid"] = uuid
            displays.append(info)
        }

        return [
            "requestId": requestId,
            "status": "success",
            "data": ["displays": displays],
        ]
    }

    private static func getSpecificDisplay(uuid: String, requestId: String) -> [String: Any] {
        for screen in NSScreen.managedScreens {
            guard let screenUUID = Bridging.getDisplayUUIDString(for: screen.displayID),
                  screenUUID == uuid else { continue }

            var info = getDisplayInfo(screen: screen, uuid: uuid)
            info["uuid"] = uuid

            return [
                "requestId": requestId,
                "status": "success",
                "data": info,
            ]
        }

        // Check if we have config for disconnected display
        if let configs = Defaults.data(forKey: .displayThawBarConfigurations)
            .flatMap({ try? JSONDecoder().decode([String: DisplayThawBarConfiguration].self, from: $0) }),
           let config = configs[uuid]
        {
            return [
                "requestId": requestId,
                "status": "success",
                "data": [
                    "uuid": uuid,
                    "name": "Disconnected Display",
                    "isConnected": false,
                ].merging(PerDisplayURIKeys.values(of: config)) { _, value in value },
            ]
        }

        return createErrorResponse(requestId: requestId, error: "Display not found", details: "UUID: \(uuid)")
    }

    private static func createErrorResponse(requestId: String, error: String, details: String? = nil) -> [String: Any] {
        var response: [String: Any] = [
            "requestId": requestId,
            "status": "error",
            "error": error,
        ]
        if let details {
            response["details"] = details
        }
        return response
    }
}
