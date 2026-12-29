//
//  LinkedMenuBarSwitch.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// One Layout poll shares a single read, and only if Native hiding couldn't hide an app.
@MainActor
final class LinkedMenuBarSwitch {
    private let read: () throws -> [String: Any]
    private lazy var items = StaleMenuBarEntries.menuItems(inPreferences: (try? read()) ?? [:])

    init(read: @escaping () throws -> [String: Any] = StaleMenuBarEntries.Store.live.read) {
        self.read = read
    }

    /// Keep the generic warning if any location is unknown or could be the app or its helper.
    func programs(for bundleID: String, appURL: URL? = nil) -> [String] {
        guard let locations = items[.init(kind: .bundle, name: bundleID)] else { return [] }
        var names = [String]()
        for location in locations {
            guard let location else { return [] }
            switch location.kind {
            case .bundle:
                guard StaleMenuBarEntries.isBundleIdentifierShaped(location.name),
                      location.name != bundleID, !location.name.hasPrefix(bundleID + ".")
                else { return [] }
                names.append(location.name)
            case .program:
                guard let name = Self.programName(location.name, outside: appURL) else { return [] }
                names.append(name)
            }
        }
        return names
    }

    private static func programName(_ path: String, outside appURL: URL?) -> String? {
        guard let url = path.hasPrefix("/") ? URL(filePath: path, directoryHint: .inferFromPath) : URL(string: path),
              url.isFileURL, url.path.hasPrefix("/"), !url.hasDirectoryPath,
              !url.lastPathComponent.isEmpty
        else { return nil }
        if let appURL, url.standardizedFileURL.pathComponents.starts(with: appURL.standardizedFileURL.pathComponents) {
            return nil
        }
        return url.lastPathComponent
    }
}
