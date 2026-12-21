//
//  IconLibrary.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Observation

/// The icon packs every image picker offers. The packs are files on disk, so the app and its
/// settings process each read them again when a picker or the library section appears.
/// Choosing an icon copies its data into the setting; nothing refers back to a pack.
@MainActor
@Observable
final class IconLibrary {
    typealias Pack = IconLibraryFolder.Pack
    typealias Icon = IconLibraryFolder.Icon
    typealias Choice = IconLibraryFolder.Choice
    typealias ImportSummary = IconLibraryFolder.ImportSummary

    /// The library every picker uses. Tests point it at an empty folder.
    static var shared = IconLibrary(directory: defaultDirectory)

    /// In the app's own Application Support folder, so Thaw Debug keeps its own packs.
    static var defaultDirectory: URL {
        URL.applicationSupportDirectory
            .appending(path: Constants.bundleIdentifier, directoryHint: .isDirectory)
            .appending(path: "Icons", directoryHint: .isDirectory)
    }

    let directory: URL

    /// How a removed pack leaves the library: to the Trash, or a test's own folder.
    @ObservationIgnored private let trash: @Sendable (URL) throws -> Void

    private(set) var packs: [Pack] = []

    /// Readings started before the latest change are dropped rather than shown over it.
    @ObservationIgnored private var generation = 0

    /// The reading under way, which every picker appearing at the same time waits for.
    @ObservationIgnored private var reloading: Task<Void, Never>?

    /// The change under way. The next one waits for it, since each reads the folder before it writes.
    @ObservationIgnored private var changing: Task<Void, Never>?

    init(directory: URL, trash: @escaping @Sendable (URL) throws -> Void = IconLibraryFolder.moveToTrash) {
        self.directory = directory
        self.trash = trash
    }

    var hasIcons: Bool {
        packs.contains { !$0.icons.isEmpty }
    }

    /// Reads the packs again, or waits for the reading already under way.
    func reload() async {
        if let reloading {
            return await reloading.value
        }
        let task = Task { await read() }
        reloading = task
        await task.value
        reloading = nil
    }

    func importFolder(_ folder: URL) async throws -> ImportSummary {
        try await change { [directory] in
            try IconLibraryFolder.importFolder(folder, into: directory)
        }
    }

    func importFiles(_ files: [URL], intoPackNamed name: String) async throws -> ImportSummary {
        try await change { [directory] in
            try IconLibraryFolder.importFiles(files, intoPackNamed: name, in: directory)
        }
    }

    func remove(_ pack: Pack) async throws {
        try await change { [trash] in try IconLibraryFolder.removePack(pack, trash: trash) }
    }

    /// Runs a change to the folder after any change before it, then reads the packs again. A change
    /// that throws is read too: an import can fail after it added some of its icons.
    private func change<T: Sendable>(_ work: @escaping @Sendable () throws -> T) async throws -> T {
        let earlier = changing
        let task = Task { () -> Result<T, any Error> in
            await earlier?.value
            let result: Result<T, any Error>
            do {
                result = try await .success(Self.run(work))
            } catch {
                result = .failure(error)
            }
            await self.read()
            return result
        }
        changing = Task { _ = await task.value }
        return try await task.value.get()
    }

    private func read() async {
        generation += 1
        let current = generation
        let found = await Self.packs(in: directory)
        guard current == generation else { return }
        packs = found
    }

    /// The icon's data and template flag, as the pickers store a picked file.
    func choice(for icon: Icon) async throws -> Choice {
        try await Self.run { try IconLibraryFolder.choice(for: icon) }
    }

    @concurrent
    private nonisolated static func packs(in directory: URL) async -> [Pack] {
        IconLibraryFolder.packs(in: directory)
    }

    @concurrent
    private nonisolated static func run<T: Sendable>(_ work: @Sendable () throws -> T) async throws -> T {
        try work()
    }
}
