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

    @MainActor
    static func send(itemID: String, isNeeded: Bool, to host: String) {
        guard let url = url(itemID: itemID, isNeeded: isNeeded) else { return }
        HostLink.open(url, in: host, activates: false)
    }
}

/// A thaw:// link for the copy of Thaw that runs the module, and not for another one that is installed.
enum HostLink {
    private static let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Thaw Widgets", category: "HostLink")

    static let widgetsSettings = URL(string: "thaw://open-settings?pane=Widgets")

    /// Returns false when that copy doesn't run. None is started for this.
    @MainActor @discardableResult
    static func open(_ url: URL, in host: String, activates: Bool) -> Bool {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: host).first?.bundleURL else { return false }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = activates
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: configuration) { _, error in
            if let error {
                log.error("Could not open \(url, privacy: .public) in Thaw: \(error.localizedDescription, privacy: .public)")
            }
        }
        return true
    }
}
