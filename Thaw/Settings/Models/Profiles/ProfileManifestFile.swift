//
//  ProfileManifestFile.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// The saved list of profiles. A list that is on disk but can't be read is not an empty one:
/// its file is left as it is, so the profiles it names are still there for a later launch.
struct ProfileManifestFile {
    let url: URL

    /// Why the list on disk could not be read. Nil when it was read, or when there is none yet.
    private(set) var loadError: (any Error)?

    /// The saved list. Empty when there is no file yet, and also when the file can't be read:
    /// loadError tells the two apart.
    mutating func load(using decoder: JSONDecoder) -> [ProfileMetadata] {
        loadError = nil
        do {
            return try decoder.decode([ProfileMetadata].self, from: Data(contentsOf: url))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        } catch {
            loadError = error
            return []
        }
    }

    /// Throws loadError rather than replace a list that could not be read.
    func save(_ profiles: [ProfileMetadata], using encoder: JSONEncoder) throws {
        try requireReadable()
        try encoder.encode(profiles).write(to: url, options: .atomic)
    }

    /// Throws loadError when the list on disk could not be read, for a caller about to write a file beside it.
    func requireReadable() throws {
        if let loadError {
            throw loadError
        }
    }
}
