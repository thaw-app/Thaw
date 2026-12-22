//
//  SettingsURIHandler+Response.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension SettingsURIHandler {
    /// Schemes no callback opens with. A public read opens with whatever handles the scheme, so it also refuses the web and messaging schemes a dump refuses; a sender's response opens only with the sender's own app.
    private static let blockedCallbackSchemes: Set<String> = ["file", "javascript", "data", "about", "blob"]

    /// Sends response via callback URL.
    /// recipient is the approved sender the response answers, or nil for a public read.
    static func sendCallbackResponse(response: [String: Any], callback: String, recipient: SettingsURISender?) -> Bool {
        // Use URLComponents to compose callbacks safely.
        guard var components = URLComponents(string: callback) else {
            diagLog.error("Settings URI Get: Invalid callback URL format: \(callback)")
            return false
        }

        guard let scheme = components.scheme?.lowercased(), !scheme.isEmpty else {
            diagLog.error("Settings URI Get: Callback URL missing scheme: \(callback)")
            return false
        }

        if blockedCallbackSchemes.contains(scheme) || scheme.hasPrefix("x-apple-") || (recipient == nil && ItemEnumerationDump.refusedCallbackSchemes.contains(scheme)) {
            diagLog.error("Settings URI Get: Callback URL scheme not allowed: \(scheme)")
            return false
        }

        guard let jsonData = try? JSONSerialization.data(withJSONObject: response, options: .sortedKeys),
              let jsonString = String(data: jsonData, encoding: .utf8)
        else {
            diagLog.error("Settings URI Get: Failed to encode callback response")
            return false
        }

        var queryItems = components.queryItems ?? []
        queryItems.append(URLQueryItem(name: "data", value: jsonString))
        components.queryItems = queryItems

        guard let callbackURL = components.url else {
            diagLog.error("Settings URI Get: Failed to compose callback URL")
            return false
        }

        let success = openCallbackURL(callbackURL, recipient)
        if success {
            diagLog.info("Settings URI Get: Sent callback via scheme: \(scheme)")
        } else {
            diagLog.error("Settings URI Get: Failed to open callback via scheme: \(scheme)")
        }
        return success
    }

    /// Sends response via distributed notification.
    static func sendBroadcastResponse(response: [String: Any]) -> Bool {
        guard let jsonData = try? JSONSerialization.data(withJSONObject: response, options: .sortedKeys),
              let jsonString = String(data: jsonData, encoding: .utf8)
        else {
            diagLog.error("Settings URI Get: Failed to encode broadcast response")
            return false
        }

        postBroadcastJSON(jsonString)

        diagLog.info("Settings URI Get: Broadcasted response via distributed notification")
        return true
    }
}
