//
//  LinkedMenuBarSwitch.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation

/// One Layout poll shares a single read, and only if Native hiding couldn't hide an app.
@MainActor
final class LinkedMenuBarSwitch {
    private let read: () throws -> [String: Any]
    private let registeredAppURLs: (String) -> [URL]
    private lazy var items = StaleMenuBarEntries.menuItems(inPreferences: (try? read()) ?? [:])

    init(
        read: @escaping () throws -> [String: Any] = StaleMenuBarEntries.Store.live.read,
        appURLs: @escaping (String) -> [URL] = { NSWorkspace.shared.urlsForApplications(withBundleIdentifier: $0) }
    ) {
        self.read = read
        registeredAppURLs = appURLs
    }

    /// Keep the generic warning if any location is unknown or could be the app or its helper.
    func programs(for bundleID: String, appURL: URL? = nil) -> [String] {
        guard let locations = items[.init(kind: .bundle, name: bundleID)] else { return [] }
        var resolvedAppURLs: [URL]?
        var names = [String]()
        var seen = Set<String>()
        for location in locations {
            guard let name = resolvedName(
                for: location,
                bundleID: bundleID,
                appURL: appURL,
                resolvedAppURLs: &resolvedAppURLs
            ) else { return [] }
            if seen.insert(name).inserted {
                names.append(name)
            }
        }
        return names
    }

    private func resolvedName(
        for location: StaleMenuBarEntries.Entry?,
        bundleID: String,
        appURL: URL?,
        resolvedAppURLs: inout [URL]?
    ) -> String? {
        guard let location else { return nil }
        switch location.kind {
        case .bundle:
            return Self.otherBundleID(location.name, excluding: bundleID)
        case .program:
            let appURLs = resolvedAppURLs ?? appURL.map { [$0] } ?? registeredAppURLs(bundleID)
            resolvedAppURLs = appURLs
            return Self.programName(location.name, outside: appURLs)
        }
    }

    private static func otherBundleID(_ candidate: String, excluding bundleID: String) -> String? {
        guard StaleMenuBarEntries.isBundleIdentifierShaped(candidate),
              candidate != bundleID,
              !candidate.hasPrefix(bundleID + ".")
        else { return nil }
        return candidate
    }

    private static func programName(_ path: String, outside appURLs: [URL]) -> String? {
        guard !appURLs.isEmpty,
              let url = path.hasPrefix("/") ? URL(filePath: path, directoryHint: .inferFromPath) : URL(string: path),
              url.isFileURL, url.path.hasPrefix("/"), !url.hasDirectoryPath,
              !url.lastPathComponent.isEmpty
        else { return nil }
        let pathComponents = url.standardizedFileURL.pathComponents
        if appURLs.contains(where: { pathComponents.starts(with: $0.standardizedFileURL.pathComponents) }) {
            return nil
        }
        return url.lastPathComponent
    }
}
