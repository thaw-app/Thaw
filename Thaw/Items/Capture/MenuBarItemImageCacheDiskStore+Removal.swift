//
//  MenuBarItemImageCacheDiskStore+Removal.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

extension MenuBarItemImageCacheDiskStore {
    /// Deletes the cache files after any save already queued, so none writes them back.
    nonisolated func removeCacheFiles() {
        let files = [cacheFileURL, legacyCacheFileURL].compactMap(\.self)
        queue.async {
            for file in files {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    /// Reads the save file once the disk work queued before this call has run. A load that starts
    /// right after removeCacheFiles() then finds the files gone, instead of reading them back first.
    nonisolated func readSaveFileAfterQueuedWork() async -> SaveFileContents? {
        guard case let .loaded(file) = await readSaveFileResultAfterQueuedWork() else { return nil }
        return file
    }

    /// Result-preserving queued read; runs reading and any stale-file removal on `queue`
    /// so a stale delete cannot race a later save. Urgent callers use a user-initiated QoS.
    nonisolated func readSaveFileResultAfterQueuedWork(urgent: Bool = false) async -> ReadResult {
        let qos: DispatchQoS = urgent ? .userInitiated : .unspecified
        return await withCheckedContinuation { continuation in
            queue.async(qos: qos) {
                continuation.resume(returning: self.readSaveFileResult())
            }
        }
    }

    /// Synchronously reads after queued work on `queue`, serializing stale-file removal
    /// with any concurrent background read and subsequent save.
    nonisolated func readSaveFileResultSync() -> ReadResult {
        queue.sync { readSaveFileResult() }
    }

    /// Atomic, so a write cut off by the process exiting leaves the previous file, not half of this one.
    static nonisolated let writeOptions: Data.WritingOptions = .atomic

    /// One picture's entry in the file. A title can end in a number of its own, so the identifier
    /// alone can't say whether its last :<number> is the instance; the load reads it from here.
    /// A picture an earlier build took keeps that mark, so the build that saves it still retakes it after a relaunch.
    static nonisolated func fileEntry(png: Data, scale: CGFloat, instanceIndex: Int, isFromEarlierBuild: Bool = false) -> [String: Any] {
        var entry: [String: Any] = ["png": png, "scale": scale]
        if instanceIndex > 0 {
            entry["instance"] = instanceIndex
        }
        if isFromEarlierBuild {
            entry[earlierBuildKey] = true
        }
        return entry
    }

    /// Blocks until the saves already queued are on disk; for the moment before the process exits.
    nonisolated func waitForQueuedSaves() {
        queue.sync { /* Returns once the queued work has run. */ }
    }
}
