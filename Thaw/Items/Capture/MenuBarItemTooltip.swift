//
//  MenuBarItemTooltip.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import ThawAXProvider

/// Tells an app's items apart. The user's name wins, then the app's own tooltip, the Accessibility title and the identity.
/// Opaque values are skipped, which leaves the app's name.
enum MenuBarItemTooltip {
    struct Labels: Equatable {
        var customName: String?
        /// For a third-party item, its app's name.
        var name: String
        /// Apple's and Thaw's items already have a name of their own.
        var keepsName: Bool
        /// The app's name says enough, and an identity such as statusItem says nothing.
        var isOnlyItem = false
        var help: String?
        var title: String?
        var tagTitle: String
    }

    /// Without `appState` the app may have other items.
    @MainActor
    static func text(for item: MenuBarItem, in appState: AppState? = nil) -> String {
        text(for: labels(for: item, customName: item.customName, among: appState?.itemInventory.managedItems ?? []))
    }

    /// The same for a caller naming many items, which finds the only items once.
    @MainActor
    static func text(for item: MenuBarItem, isOnlyItem: Bool) -> String {
        var labels = labels(for: item, customName: item.customName)
        labels.isOnlyItem = isOnlyItem
        return text(for: labels)
    }

    /// The unique identifiers of the items that are the only one listed for their app.
    static func onlyItemIDs(among items: [MenuBarItem]) -> Set<String> {
        Set(Dictionary(grouping: items, by: \.tag.namespace).values.filter { $0.count == 1 }.map { $0[0].uniqueIdentifier })
    }

    @MainActor
    static func labels(for item: MenuBarItem, customName: String?, among items: [MenuBarItem] = []) -> Labels {
        let namespace = item.tag.namespace
        let keepsName = item.isControlItem || item.tag.isThawOwnedNamespace || !namespace.isString
            || SharedConstants.isAppleBundleIdentifier(namespace.description)
        // An item that is not listed can have siblings that are not listed either.
        let siblings = items.filter { $0.tag.namespace == namespace }
        return Labels(
            customName: customName,
            name: MenuBarItemDisplayName.displayName(for: item, customNames: [:]),
            keepsName: keepsName,
            isOnlyItem: siblings.count == 1 && siblings.first?.uniqueIdentifier == item.uniqueIdentifier,
            help: keepsName ? nil : MenuBarItemHelpMemo.help(for: item.tag),
            title: item.title,
            tagTitle: item.tag.title
        )
    }

    nonisolated static func text(for labels: Labels) -> String {
        if let custom = labels.customName?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        let app = labels.name
        guard !labels.keepsName else { return app }
        if let help = human(labels.help, app: app) {
            return help.localizedCaseInsensitiveContains(app) ? help : "\(app): \(help)"
        }
        // Without a title of its own an item is read with its identifier as the title, which has no spaces.
        let titleIsIdentity = labels.title == labels.tagTitle && !labels.tagTitle.contains(" ")
        if !(labels.isOnlyItem && titleIsIdentity), let title = human(labels.title, app: app).flatMap({ detail(in: $0, app: app) }) {
            return "\(app): \(title)"
        }
        if !labels.isOnlyItem, let identity = humanized(labels.tagTitle), !same(identity, app) {
            return "\(app): \(identity)"
        }
        return app
    }

    /// Nil when empty, opaque, a bundle identifier or just the app's name.
    nonisolated static func human(_ value: String?, app: String) -> String? {
        guard let value else { return nil }
        let trimmed = value.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !trimmed.isEmpty, !isOpaque(trimmed), !isBundleStyle(trimmed), !same(trimmed, app) else { return nil }
        return trimmed
    }

    /// "iStat Menus Sensors" is "Sensors".
    nonisolated static func detail(in title: String, app: String) -> String? {
        guard title.lowercased().hasPrefix(app.lowercased()) else { return title }
        let tail = title.dropFirst(app.count)
        // "Clockwork Pro" is not Clock's "work Pro".
        if let next = tail.first, next.isLetter || next.isNumber { return title }
        let rest = tail.trimmingCharacters(in: CharacterSet(charactersIn: " :-,").union(.whitespaces))
        return rest.isEmpty || isOpaque(rest) ? nil : rest
    }

    /// "com.bjango.istatmenus.cpu" and "status:cpu" are "CPU".
    nonisolated static func humanized(_ tagTitle: String) -> String? {
        var core = Substring(tagTitle.trimmingCharacters(in: .whitespacesAndNewlines))
        if let colon = core.lastIndex(of: ":") {
            core = core[core.index(after: colon)...]
        }
        if isBundleStyle(String(core)), let last = core.split(separator: ".").last {
            core = last
        }
        guard !isOpaque(String(core)) else { return nil }
        let words = core.split(whereSeparator: { " _-.".contains($0) }).map(word)
        let result = words.joined(separator: " ")
        return result.isEmpty || isOpaque(result) ? nil : result
    }

    /// Read as letters, not as words.
    private nonisolated static let abbreviations: Set<String> = ["cpu", "gpu", "ram", "ssd", "hdd", "vpn", "usb", "dns", "ip", "fps", "io", "vm", "lan", "wan", "ups", "nfc"]

    private nonisolated static func word(_ token: Substring) -> String {
        guard token == token.lowercased() else { return String(token) }
        return abbreviations.contains(String(token)) ? token.uppercased() : token.prefix(1).uppercased() + token.dropFirst()
    }

    /// UUIDs, AppKit's Item-0 and _NS:12 placeholders, and values with no letters.
    nonisolated static func isOpaque(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if !trimmed.contains(where: \.isLetter) {
            return true
        }
        return trimmed.wholeMatch(of: OpaquePatterns.uuid) != nil
            || trimmed.wholeMatch(of: OpaquePatterns.numberedItem) != nil
            || trimmed.wholeMatch(of: OpaquePatterns.placeholder) != nil
    }

    nonisolated static func isBundleStyle(_ value: String) -> Bool {
        value.wholeMatch(of: OpaquePatterns.bundle) != nil
    }

    private nonisolated static func same(_ lhs: String, _ rhs: String) -> Bool {
        lhs.compare(rhs, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }
}

/// A regex literal is parsed again on every evaluation, and the bars ask on every draw.
private enum OpaquePatterns {
    static nonisolated(unsafe) let uuid = /(?i)[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/
    static nonisolated(unsafe) let numberedItem = /(?i)item[-_ ]?\d+/
    static nonisolated(unsafe) let placeholder = /_NS:\d+/
    static nonisolated(unsafe) let bundle = /[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+){2,}/
}
