//
//  PickedFileAccess.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import UniformTypeIdentifiers

/// Access to one protected file the user picks in an open panel, kept across
/// launches as a bookmark.
///
/// Group containers of other apps refuse every read until the user selects the
/// file themselves; the panel runs in the system's process and hands the
/// selection back with the access. MenuBarLayoutTableAccess does the same
/// for the menu bar's layout table.
/// Thaw and Punkto each make their own, with their own wording.
@MainActor
public final class PickedFileAccess {
    private let fileURL: URL
    private let bookmarkKey: String
    private let title: String
    private let message: String
    private let prompt: String
    /// Where the bookmark is kept. Tests pass a scratch suite.
    private let defaults: UserDefaults
    /// Shows the configured panel and returns what was picked. Tests answer in its place.
    private let choose: @MainActor (NSOpenPanel) -> URL?
    private var scopedURL: URL?
    private let diagLog = DiagLog(category: "PickedFileAccess")

    public init(
        fileURL: URL,
        bookmarkKey: String,
        title: String,
        message: String,
        prompt: String,
        defaults: UserDefaults = .standard,
        choose: @escaping @MainActor (NSOpenPanel) -> URL? = PickedFileAccess.runModal
    ) {
        self.fileURL = fileURL
        self.defaults = defaults
        self.choose = choose
        self.bookmarkKey = bookmarkKey
        self.title = title
        self.message = message
        self.prompt = prompt
    }

    /// Whether the file can be read now.
    public var hasAccess: Bool {
        activateIfNeeded()
        return isReadable
    }

    /// About runs in another process. A diagnostic read must not replace or
    /// discard a grant the picker may have saved since we read the bookmark.
    public var hasAccessForDiagnostics: Bool {
        let temporary = startAccess(updatingBookmark: false)
        defer { temporary?.stopAccessingSecurityScopedResource() }
        return isReadable
    }

    private var isReadable: Bool {
        return FileManager.default.isReadableFile(atPath: fileURL.path)
            && NSDictionary(contentsOf: fileURL) != nil
    }

    /// Recovery requires its own read/write grant, not an older read-only one.
    public var hasReadWriteAccess: Bool {
        guard hasAccess, defaults.data(forKey: bookmarkKey) != nil else { return false }
        do {
            let handle = try FileHandle(forWritingTo: fileURL)
            try handle.close()
            return true
        } catch {
            return false
        }
    }

    /// Resolves the stored bookmark and takes its scope, once.
    public func activateIfNeeded() {
        if scopedURL == nil {
            scopedURL = startAccess(updatingBookmark: true)
        }
    }

    private func startAccess(updatingBookmark: Bool) -> URL? {
        guard let data = defaults.data(forKey: bookmarkKey) else { return nil }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            if updatingBookmark { defaults.removeObject(forKey: bookmarkKey) }
            return nil
        }
        let started = url.startAccessingSecurityScopedResource()
        if updatingBookmark, isStale {
            store(url)
        }
        return started ? url : nil
    }

    /// Shows the panel on the file's folder. Returns whether the user picked
    /// that file.
    public func requestAccessViaOpenPanel() -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.propertyList]
        panel.directoryURL = fileURL.deletingLastPathComponent()
        panel.title = title
        panel.message = message
        panel.prompt = prompt
        guard let picked = choose(panel),
              picked.standardizedFileURL.path == fileURL.standardizedFileURL.path
        else {
            diagLog.info("No access to \(fileURL.lastPathComponent): the panel closed without that file")
            return false
        }
        store(picked)
        scopedURL?.stopAccessingSecurityScopedResource()
        scopedURL = nil
        activateIfNeeded()
        diagLog.info("Access granted to \(fileURL.lastPathComponent)")
        return true
    }

    /// The system panel, run modally in front of everything else.
    public static func runModal(_ panel: NSOpenPanel) -> URL? {
        NSApp.activate()
        return panel.runModal() == .OK ? panel.url : nil
    }

    private func store(_ url: URL) {
        let data = (try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil))
            ?? (try? url.bookmarkData(includingResourceValuesForKeys: nil, relativeTo: nil))
        if let data {
            defaults.set(data, forKey: bookmarkKey)
        }
    }
}
