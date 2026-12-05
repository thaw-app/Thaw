//
//  PunktoItemLinks.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// What another app can ask about the Punkto Bar's list by a punkto:// link, so it can show the
/// list in the Punkto Bar's place. The links and the answer follow Thaw's get-items and open-item.
nonisolated enum PunktoItemRequest: Equatable {
    /// Sends the list to `callback`, a link the asking app handles.
    case list(callback: URL, requestID: String?)
    /// Opens an item the way a click in the Punkto Bar does. `secondary` opens its right-click menu.
    case open(id: String, secondary: Bool)

    init?(url: URL) {
        guard url.scheme?.lowercased() == "punkto", let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let value = { name in components.queryItems?.first { $0.name == name }?.value }
        switch url.host?.lowercased() {
        case "get-items":
            guard let callback = value("callback").flatMap(URL.init(string:)) else { return nil }
            self = .list(callback: callback, requestID: value("requestId"))
        case "open-item":
            guard let id = value("id"), !id.isEmpty else { return nil }
            self = .open(id: id, secondary: value("button")?.lowercased() == "right")
        default:
            return nil
        }
    }
}

nonisolated enum PunktoItemLinks {
    /// What one item of the list says. `symbol` names the SF Symbol of one of Apple's own items,
    /// which has no app to take an icon from.
    struct Item: Equatable {
        let id: String
        let name: String
        var bundleID: String?
        var symbol: String?
    }

    /// Thaw's schemes for a public read: web and messaging schemes would carry the list off the Mac,
    /// and the rest run code or read files. Punkto never answers itself.
    static let refusedCallbackSchemes: Set<String> = [
        "http", "https", "ftp", "ftps", "sftp", "ws", "wss", "mailto", "sms", "tel",
        "file", "javascript", "data", "about", "blob", "punkto",
    ]

    /// The callback link carrying the list, or nil for a callback the list may not go to.
    /// `hasFoundItems` is false until the bar has been read, so an empty list means "not yet".
    static func reply(to callback: URL, requestID: String?, items: [Item], hasFoundItems: Bool) -> URL? {
        guard var components = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              let scheme = components.scheme?.lowercased(),
              !refusedCallbackSchemes.contains(scheme), !scheme.hasPrefix("x-apple-")
        else { return nil }
        var root: [String: Any] = [
            "operation": "get-items",
            "status": "success",
            "data": [
                "version": 1,
                "hasFoundItems": hasFoundItems,
                "items": items.map { item in
                    var entry = ["id": item.id, "name": item.name, "section": "hidden"]
                    entry["bundleId"] = item.bundleID
                    entry["symbol"] = item.symbol
                    return entry
                },
            ] as [String: Any],
        ]
        root["requestId"] = requestID
        guard let json = try? JSONSerialization.data(withJSONObject: root, options: .sortedKeys),
              let text = String(data: json, encoding: .utf8)
        else { return nil }
        // A `data` the callback already carries would be read in place of the answer.
        components.queryItems = (components.queryItems ?? []).filter { $0.name != "data" } + [URLQueryItem(name: "data", value: text)]
        return components.url
    }

    /// Whether the link's handler is one of the browsers.
    static func opensInBrowser(_ url: URL, handler: URL?, browsers: [URL]) -> Bool {
        guard let handler else { return false }
        return browsers.contains { $0.standardizedFileURL == handler.standardizedFileURL }
    }
}

/// Answers the item links from what the Punkto Bar lists, and tells other apps when that changes.
@MainActor
final class PunktoItemLinkHandler {
    struct Environment {
        /// The Punkto Bar's list, or nothing while Punkto can't hide. An open looks its item up here.
        var entries: () -> [PunktoHiddenItem]
        /// Whether Punkto is hiding now; the list is empty while it isn't.
        var isHiding: () -> Bool = { true }
        /// Whether the bar has been read, so the list is more than a guess.
        var hasRead: () -> Bool = { true }
        var open: (_ entry: PunktoHiddenItem, _ secondary: Bool) async -> Bool
        var symbol: @MainActor (String) -> String = AppIconView.symbol(for:)
        var send: @MainActor (URL) -> Void = PunktoItemLinkHandler.send
        var post: () -> Void = { PunktoSignal.itemsChanged.post() }
        /// Looks at the bar for a chosen app the last read didn't have, as when the Punkto Bar opens.
        var look: () async -> Void = {}
    }

    private let environment: Environment
    private var opening: Task<Void, Never>?
    private var lastListed: [String]?

    init(environment: Environment) {
        self.environment = environment
    }

    func handle(_ request: PunktoItemRequest) {
        switch request {
        case let .list(callback, requestID):
            let entries = listed()
            guard let reply = PunktoItemLinks.reply(to: callback, requestID: requestID, items: items(of: entries), hasFoundItems: environment.hasRead()) else {
                PunktoModel.log.warning("get-items: no answer goes to \(callback.scheme ?? "", privacy: .public)")
                return
            }
            environment.send(reply)
            // The asker holds this list now, so the next different one is a change to it.
            lastListed = entries.map(\.id)
            Task {
                await environment.look()
                noteChange()
            }
        case let .open(id, secondary):
            guard let entry = environment.entries().first(where: { $0.id == id }) else {
                PunktoModel.log.warning("open-item: no such item")
                return
            }
            // The opener takes one open at a time, with the Punkto Bar's clicks.
            opening = Task {
                if await !environment.open(entry, secondary) {
                    PunktoModel.log.error("open-item couldn't open \(entry.id, privacy: .public)")
                }
            }
        }
    }

    /// Returns once the open under way has ended.
    func finishOpening() async {
        await opening?.value
    }

    /// Posts the change notice when the list is no longer the one last seen. It carries nothing:
    /// the other app asks again. The first look only remembers the list.
    func noteChange() {
        let listed = listed().map(\.id)
        defer { lastListed = listed }
        if let lastListed, lastListed != listed {
            environment.post()
        }
    }

    private func listed() -> [PunktoHiddenItem] {
        environment.isHiding() ? environment.entries() : []
    }

    private func items(of entries: [PunktoHiddenItem]) -> [PunktoItemLinks.Item] {
        entries.map { entry in
            let isSystem = entry.bundleID.hasPrefix(PunktoInventory.systemPrefix)
            return PunktoItemLinks.Item(
                id: entry.id,
                name: entry.name,
                bundleID: isSystem ? nil : entry.bundleID,
                symbol: isSystem ? environment.symbol(entry.name) : nil
            )
        }
    }

    /// Hands the answer to the app that takes the link, without bringing it forward. Never to a
    /// browser, which could load its own scheme as a web address.
    private static func send(_ url: URL) {
        let workspace = NSWorkspace.shared
        let browsers = URL(string: "https://example.com").map(workspace.urlsForApplications(toOpen:)) ?? []
        guard !PunktoItemLinks.opensInBrowser(url, handler: workspace.urlForApplication(toOpen: url), browsers: browsers) else {
            PunktoModel.log.warning("get-items: no answer goes to a browser")
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        NSWorkspace.shared.open(url, configuration: configuration)
    }
}
