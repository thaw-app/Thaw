//
//  PickedFileAccessTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation
@testable import MenuBarModel
import Testing

/// The access checks that need no open panel: what counts as readable, and
/// that recovery's read/write grant is its own bookmark, not an inherited one.
@MainActor
@Suite("Picked file access")
struct PickedFileAccessTests {
    private let bookmarkKey = "PickedFileAccessTests.bookmark"

    /// Runs body with a property list in a scratch folder and an empty scratch defaults suite.
    private func withFixture(_ body: (URL, UserDefaults) throws -> Void) throws {
        let scratch = FileManager.default.temporaryDirectory.appending(path: "PickedFileAccessTests.\(UUID().uuidString)")
        let folder = scratch.appending(path: "files", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A full path as the suite name keeps the scratch settings in the temporary folder.
        let suiteName = scratch.appending(path: "defaults").path
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            UserDefaults.standard.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: scratch)
        }
        let file = folder.appendingPathComponent("list.plist")
        try #require(NSDictionary(dictionary: ["apps": ["com.example.app"]]).write(to: file, atomically: true))
        try body(file, defaults)
    }

    /// The same bookmark the app stores after the panel: security-scoped where the system allows it.
    private func bookmark(for file: URL) throws -> Data {
        if let scoped = try? file.bookmarkData(options: [.withSecurityScope]) {
            return scoped
        }
        return try file.bookmarkData()
    }

    private func access(to file: URL, defaults: UserDefaults) -> PickedFileAccess {
        PickedFileAccess(fileURL: file, bookmarkKey: bookmarkKey, title: "Title", message: "Message", prompt: "Grant", defaults: defaults)
    }

    @Test("A readable property list is accessible; a missing or malformed one is not")
    func readAccessNeedsAReadablePropertyList() throws {
        try withFixture { file, defaults in
            #expect(access(to: file, defaults: defaults).hasAccess)

            let missing = file.deletingLastPathComponent().appendingPathComponent("missing.plist")
            #expect(!access(to: missing, defaults: defaults).hasAccess)

            let garbage = file.deletingLastPathComponent().appendingPathComponent("garbage.plist")
            try Data("not a property list".utf8).write(to: garbage)
            #expect(!access(to: garbage, defaults: defaults).hasAccess)
        }
    }

    @Test("A diagnostic read leaves bookmark repair to the process that owns the grant")
    func diagnosticReadPreservesBookmark() throws {
        try withFixture { file, defaults in
            let invalid = Data("invalid bookmark".utf8)
            defaults.set(invalid, forKey: bookmarkKey)
            let picked = access(to: file, defaults: defaults)
            let invalidProbe = picked.diagnosticProbe
            #expect(invalidProbe())
            #expect(defaults.data(forKey: bookmarkKey) == invalid)

            let replacement = try bookmark(for: file)
            defaults.set(replacement, forKey: bookmarkKey)
            let probe = picked.diagnosticProbe
            #expect(probe())
            #expect(defaults.data(forKey: bookmarkKey) == replacement)
            try FileManager.default.removeItem(at: file)
            #expect(!probe())
            #expect(defaults.data(forKey: bookmarkKey) == replacement)
        }
    }

    @Test("A diagnostic probe reports actual access and leaves a newer grant alone")
    func diagnosticProbeUsesOnlyItsSnapshot() throws {
        try withFixture { file, defaults in
            let original = try bookmark(for: file)
            let replacement = Data("replacement".utf8)
            defaults.set(original, forKey: bookmarkKey)
            let snapshot = defaults.data(forKey: bookmarkKey)
            let granted = PickedFileAccess.checkForDiagnostics(bookmark: snapshot) {
                defaults.set(replacement, forKey: bookmarkKey)
                return false
            }
            #expect(!granted)
            #expect(defaults.data(forKey: bookmarkKey) == replacement)
            #expect(PickedFileAccess.checkForDiagnostics(bookmark: nil) { true })
            #expect(!PickedFileAccess.checkForDiagnostics(bookmark: replacement) { false })
        }
    }

    @Test("Read/write access needs this access's own bookmark, not just a readable file")
    func readWriteAccessNeedsItsOwnGrant() throws {
        try withFixture { file, defaults in
            let ungranted = access(to: file, defaults: defaults)
            #expect(ungranted.hasAccess)
            #expect(!ungranted.hasReadWriteAccess, "A file readable without a grant was not granted for writing")

            defaults.set(try bookmark(for: file), forKey: bookmarkKey)
            #expect(access(to: file, defaults: defaults).hasReadWriteAccess)
        }
    }

    @Test("A bookmark for a file that cannot be written is not read/write access")
    func readOnlyFileIsNotReadWriteAccess() throws {
        try withFixture { file, defaults in
            defaults.set(try bookmark(for: file), forKey: bookmarkKey)
            try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path) }

            let readOnly = access(to: file, defaults: defaults)
            #expect(readOnly.hasAccess)
            #expect(!readOnly.hasReadWriteAccess)
        }
    }

    @Test("A stored bookmark that no longer resolves is forgotten")
    func unresolvableBookmarkIsRemoved() throws {
        try withFixture { file, defaults in
            defaults.set(Data("not a bookmark".utf8), forKey: bookmarkKey)
            let stale = access(to: file, defaults: defaults)

            stale.activateIfNeeded()

            #expect(defaults.data(forKey: bookmarkKey) == nil)
            #expect(!stale.hasReadWriteAccess)
        }
    }

    @Test("The bookmark is kept in the store the access was given, under its own key")
    func bookmarkStoreIsInjected() throws {
        try withFixture { file, defaults in
            let other = "PickedFileAccessTests.other"
            defaults.set(try bookmark(for: file), forKey: other)
            #expect(!access(to: file, defaults: defaults).hasReadWriteAccess)
            #expect(PickedFileAccess(
                fileURL: file, bookmarkKey: other, title: "Title", message: "Message", prompt: "Grant", defaults: defaults
            ).hasReadWriteAccess)
            #expect(UserDefaults.standard.data(forKey: other) == nil)
        }
    }

    @Test("The panel opens on the file's folder, for property lists only, with this access's copy")
    func panelIsConfiguredForTheFile() throws {
        try withFixture { file, defaults in
            var shown: NSOpenPanel?
            let access = PickedFileAccess(
                fileURL: file, bookmarkKey: bookmarkKey, title: "Title", message: "Message", prompt: "Grant", defaults: defaults
            ) { panel in
                shown = panel
                return nil
            }

            #expect(!access.requestAccessViaOpenPanel())

            let panel = try #require(shown)
            #expect(panel.canChooseFiles)
            #expect(!panel.canChooseDirectories)
            #expect(!panel.allowsMultipleSelection)
            #expect(panel.allowedContentTypes == [.propertyList])
            #expect(panel.directoryURL?.standardizedFileURL.path == file.deletingLastPathComponent().standardizedFileURL.path)
            #expect(panel.title == "Title")
            #expect(panel.message == "Message")
            #expect(defaults.data(forKey: bookmarkKey) == nil, "a closed panel grants nothing")
        }
    }

    @Test("Picking the file stores a bookmark that grants read/write access")
    func pickingTheFileGrantsAccess() throws {
        try withFixture { file, defaults in
            let access = PickedFileAccess(
                fileURL: file, bookmarkKey: bookmarkKey, title: "Title", message: "Message", prompt: "Grant", defaults: defaults
            ) { _ in file }

            #expect(access.requestAccessViaOpenPanel())

            let data = try #require(defaults.data(forKey: bookmarkKey))
            var isStale = false
            let resolved = try URL(resolvingBookmarkData: data, bookmarkDataIsStale: &isStale)
            #expect(resolved.standardizedFileURL.path == file.standardizedFileURL.path)
            #expect(access.hasReadWriteAccess)
        }
    }

    @Test("Picking the file without gaining read access reports failure")
    func pickingFileWithoutReadAccessReportsFailure() throws {
        try withFixture { file, defaults in
            let access = PickedFileAccess(
                fileURL: file, bookmarkKey: bookmarkKey, title: "Title", message: "Message", prompt: "Grant", defaults: defaults
            ) { _ in
                try? FileManager.default.removeItem(at: file)
                return file
            }

            #expect(!access.requestAccessViaOpenPanel())
            #expect(!access.hasAccess)
        }
    }

    @Test("A request while the open panel is up does not present another panel")
    func reentrantPanelRequestDoesNotStackPanels() throws {
        try withFixture { file, defaults in
            var panelCount = 0
            var innerResult: Bool?
            var access: PickedFileAccess?
            access = PickedFileAccess(
                fileURL: file, bookmarkKey: bookmarkKey, title: "Title", message: "Message", prompt: "Grant", defaults: defaults
            ) { _ in
                panelCount += 1
                innerResult = access?.requestAccessViaOpenPanel()
                return file
            }
            let openedAccess = try #require(access)

            #expect(openedAccess.requestAccessViaOpenPanel())
            #expect(panelCount == 1)
            #expect(innerResult == true)
        }
    }

    @Test("Picking a different file grants nothing")
    func pickingAnotherFileIsRefused() throws {
        try withFixture { file, defaults in
            let other = file.deletingLastPathComponent().appendingPathComponent("other.plist")
            try #require(NSDictionary(dictionary: [:]).write(to: other, atomically: true))
            let access = PickedFileAccess(
                fileURL: file, bookmarkKey: bookmarkKey, title: "Title", message: "Message", prompt: "Grant", defaults: defaults
            ) { _ in other }

            #expect(!access.requestAccessViaOpenPanel())

            #expect(defaults.data(forKey: bookmarkKey) == nil)
            #expect(!access.hasReadWriteAccess)
        }
    }
}
