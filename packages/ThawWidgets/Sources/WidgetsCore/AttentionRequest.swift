//
//  AttentionRequest.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import os

/// Asks Thaw to show a hidden item, and to hide it again, with the links other apps use. Thaw lets go of what a
/// module holds when the module quits, and the hold ends with Thaw itself.
enum AttentionRequest {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Thaw Widgets", category: "Attention")

    static func url(itemID: String, isNeeded: Bool) -> URL? {
        var components = URLComponents()
        components.scheme = "thaw"
        components.host = isNeeded ? "reveal-item" : "release-item"
        components.queryItems = [URLQueryItem(name: "item-id", value: itemID)] + (isNeeded ? [URLQueryItem(name: "hold", value: "true")] : [])
        return components.url
    }

    /// Thaw takes links from a module signed like itself without asking. It would ask about any other, and a card
    /// must not be what brings up a question.
    static func isTrusted(ownTeam: String?, hostTeam: String?) -> Bool {
        ownTeam != nil && ownTeam == hostTeam
    }

    @MainActor
    static func isTrusted(by host: String) -> Bool {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: host),
              let info = try? CodeSignature(appAt: app).signingInformation()
        else { return false }
        return isTrusted(ownTeam: CodeSigningInfo.processTeamIdentifier, hostTeam: CodeSignature.teamIdentifier(in: info))
    }

    /// Goes to the copy of Thaw that runs. Without one nothing is hidden, and none is started for this.
    @MainActor
    static func send(itemID: String, isNeeded: Bool, to host: String) {
        guard let url = url(itemID: itemID, isNeeded: isNeeded),
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: host).first?.bundleURL
        else { return }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: configuration) { _, error in
            if let error {
                log.error("Could not ask Thaw about \(itemID, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
