//
//  StaleMenuBarEntries.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Control Center's trackedApplications list never drops an app, even after the app is deleted.
nonisolated enum StaleMenuBarEntries {
    nonisolated enum EntryKind: String, Codable, Sendable {
        case bundle
        case program
    }

    /// By bundle identifier, or a program without one by its file URL.
    nonisolated struct Entry: Codable, Hashable, Sendable {
        var kind: EntryKind
        var name: String
    }

    static let listKey = "trackedApplications"

    /// Nil for an unknown shape, which is always kept.
    static func entry(forKey key: Any) -> Entry? {
        let key = key as? [String: Any]
        if let id = (key?["bundle"] as? [String: Any])?["_0"] as? String {
            return Entry(kind: .bundle, name: id)
        }
        let location = (key?["adhocBinary"] as? [String: Any])?["_0"] as? [String: Any]
        return (location?["relative"] as? String).map { Entry(kind: .program, name: $0) }
    }

    /// No list is an empty list. A list in another form must not read as one with nothing to remove.
    static func hasReadableList(_ preferences: [String: Any]) -> Bool {
        guard let value = preferences[listKey] else { return true }
        guard let data = value as? Data, let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [Any] else { return false }
        guard list.count.isMultiple(of: 2) else { return false }
        // A list none of whose keys is known is in a new form, not a list of nothing.
        return list.isEmpty || stride(from: 0, to: list.count, by: 2).contains { entry(forKey: list[$0]) != nil }
    }

    /// Once each, sorted by name.
    static func entries(inPreferences preferences: [String: Any]) -> [Entry] {
        var found = Set<Entry>()
        _ = removing({ entry in
            found.insert(entry)
            return false
        }, fromPreferences: preferences)
        return found.sorted { $0.name < $1.name }
    }

    /// The menu items each entry's record governs, which can belong to a helper installed apart from the app. Nil for an unknown shape.
    static func menuItems(inPreferences preferences: [String: Any]) -> [Entry: [Entry?]] {
        guard let data = preferences[listKey] as? Data,
              let list = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [Any], list.count.isMultiple(of: 2)
        else { return [:] }
        return stride(from: 0, to: list.count, by: 2).reduce(into: [:]) { items, index in
            guard let owner = entry(forKey: list[index]),
                  let locations = (list[index + 1] as? [String: Any])?["menuItemLocations"] as? [Any]
            else { return }
            items[owner, default: []] += locations.map { entry(forKey: $0) }
        }
    }

    /// Leaves the maps of iPhone apps alone: those apps are never installed here and would all look removed.
    static func removing(_ doomed: Set<Entry>, fromPreferences preferences: [String: Any]) -> [String: Any] {
        removing(doomed.contains, fromPreferences: preferences)
    }

    private static func removing(_ isDoomed: (Entry) -> Bool, fromPreferences preferences: [String: Any]) -> [String: Any] {
        preferences.reduce(into: [:]) { result, pair in
            let (key, value) = pair
            result[key] = value
            guard key == listKey,
                  let data = value as? Data,
                  let inner = try? PropertyListSerialization.propertyList(from: data, format: nil)
            else { return }
            var edited: Any?
            if let list = inner as? [Any], list.count.isMultiple(of: 2) {
                let kept = stride(from: 0, to: list.count, by: 2).flatMap { index -> [Any] in
                    entry(forKey: list[index]).map(isDoomed) == true ? [] : [list[index], list[index + 1]]
                }
                edited = kept.count == list.count ? nil : kept
            }
            if let edited, let encoded = try? PropertyListSerialization.data(fromPropertyList: edited, format: .binary, options: 0) {
                result[key] = encoded
            }
        }
    }

    /// Only such names are looked up, which also keeps them safe in a Spotlight query.
    static func isBundleIdentifierShaped(_ name: String) -> Bool {
        name.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9-]*(\.[A-Za-z0-9_-]+)+/) != nil
    }

    /// A helper such as com.example.App.helper.Renderer belongs to com.example.App.
    static func possibleOwners(of bundleID: String) -> [String] {
        let parts = bundleID.split(separator: ".", omittingEmptySubsequences: false)
        return [bundleID] + stride(from: parts.count - 1, through: 3, by: -1).map {
            parts.prefix($0).joined(separator: ".")
        }
    }
}

nonisolated extension StaleMenuBarEntries {
    nonisolated enum Verdict: Sendable {
        case present
        case gone
        /// Nothing was found, but by a search that cannot be trusted or at a path on a disk that is not connected.
        case unsure
    }

    /// Anything it cannot prove gone counts as present.
    nonisolated struct Liveness: Sendable {
        var running: Set<String>
        /// By bundle identifier.
        var registered: @Sendable (String) -> [URL]
        /// By bundle identifier. Nil when the search failed.
        var indexed: @Sendable (String) async -> [URL]?
        var exists: @Sendable (URL) -> Bool
        var trash: URL
        /// Thaw's own entries are never removed.
        var own: String?
        /// False when Spotlight does not find this app itself, so its silence about another proves nothing.
        var spotlightAnswers = true

        /// Running, then Launch Services, then Spotlight, each outside the Trash, for the app and every app it may belong to.
        func verdict(_ entry: Entry) async -> Verdict {
            guard entry.kind == .bundle else {
                guard let url = entry.name.hasPrefix("file:") ? URL(string: entry.name) : URL(filePath: entry.name), !isOnDisk(url) else { return .present }
                return isOnMissingVolume(url) ? .unsure : .gone
            }
            guard Self.mayBeGone(entry.name, own: own) else { return .present }
            var wasTrashed = false
            var isAway = false
            for owner in possibleOwners(of: entry.name) {
                let known = registered(owner)
                guard !running.contains(owner), !known.contains(where: isOnDisk),
                      let listed = await indexed(owner), !listed.contains(where: isOnDisk)
                else { return .present }
                wasTrashed = wasTrashed || (known + listed).contains(where: isInTrash)
                isAway = isAway || (known + listed).contains(where: isOnMissingVolume)
            }
            guard !isAway else { return .unsure }
            return spotlightAnswers || wasTrashed ? .gone : .unsure
        }

        /// Whether an entry found gone is here again. Leaves Spotlight out, so it can run right before the write.
        func isBack(_ entry: Entry) -> Bool {
            guard entry.kind == .bundle else {
                return isOnDisk(entry.name.hasPrefix("file:") ? URL(string: entry.name) : URL(filePath: entry.name))
            }
            return possibleOwners(of: entry.name).contains { running.contains($0) || registered($0).contains(where: isOnDisk) }
        }

        /// Removing a record brings back every item it hides, so one still here, or of an unknown shape, keeps it.
        func verdict(_ entry: Entry, governing items: [Entry?]) async -> Verdict {
            var result = await verdict(entry)
            for item in items where item != entry && result != .present {
                guard let item else { return .present }
                let next = await verdict(item)
                result = next == .gone ? result : next
            }
            return result
        }

        /// The same checks, with Spotlight asked for this app first.
        func verifyingSpotlight() async -> Self {
            guard let own else { return self }
            var verified = self
            verified.spotlightAnswers = await indexed(own)?.isEmpty == false
            return verified
        }

        static func mayBeGone(_ id: String, own: String?) -> Bool {
            guard isBundleIdentifierShaped(id), !id.lowercased().hasPrefix("com.apple.") else { return false }
            return own.map { id != $0 && !id.hasPrefix($0 + ".") } ?? true
        }

        /// A deleted app sits in the Trash until it is emptied.
        func isOnDisk(_ url: URL?) -> Bool {
            guard let url else { return true }
            return !isInTrash(url) && exists(url)
        }

        func isInTrash(_ url: URL) -> Bool {
            let trashPath = trash.standardizedFileURL.path(percentEncoded: false)
            let path = url.standardizedFileURL.path(percentEncoded: false)
            return path.hasPrefix(trashPath.hasSuffix("/") ? trashPath : trashPath + "/")
        }

        /// A path on a disk that is not connected neither shows the app nor proves it gone.
        func isOnMissingVolume(_ url: URL) -> Bool {
            let parts = url.standardizedFileURL.pathComponents
            guard parts.count > 3, parts[1] == "Volumes" else { return false }
            return !exists(URL(filePath: "/Volumes/" + parts[2]))
        }
    }

    /// What a search found, and which of it starts unchecked.
    nonisolated struct Found: Equatable, Sendable {
        var entries: [Entry]
        var unsure: Set<Entry> = []
    }

    static func found(among entries: [Entry], menuItems: [Entry: [Entry?]] = [:], liveness: Liveness) async -> Found {
        var found = Found(entries: [])
        for entry in entries {
            let verdict = await liveness.verdict(entry, governing: menuItems[entry] ?? [])
            guard verdict != .present else { continue }
            found.entries.append(entry)
            if verdict == .unsure {
                found.unsure.insert(entry)
            }
        }
        return found
    }
}
