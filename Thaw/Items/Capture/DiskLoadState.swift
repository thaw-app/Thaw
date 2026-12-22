//
//  DiskLoadState.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

/// Where the image cache's lazy disk load stands. A save during a load would rewrite the file
/// without the pictures not merged yet, so it is held until the load is done.
nonisolated struct DiskLoadState: Equatable {
    /// Bumped whenever the cache is emptied on purpose. A load merges only under the generation it started with.
    private(set) var generation = 0
    private(set) var isInFlight = false
    private(set) var isSaveOwed = false
    private(set) var readFailed = false

    mutating func began() {
        isInFlight = true
        readFailed = false
    }

    /// Whether a save must wait for the load in flight; the save is then owed.
    mutating func holdsSave() -> Bool {
        guard isInFlight else { return false }
        isSaveOwed = true
        return true
    }

    /// Records a read failure for the load started in generation, suppressing overwrites of the unreadable file.
    mutating func noteReadFailed(generation loadGeneration: Int) {
        guard loadGeneration == generation else { return }
        readFailed = true
    }

    /// Clears a previous read failure after a synchronous load confirms the file is readable or absent.
    mutating func clearReadFailure() {
        readFailed = false
    }

    /// The load is done. Returns whether a save was held for it and should run now (never after a read failure).
    mutating func finished() -> Bool {
        defer { isSaveOwed = false }
        isInFlight = false
        return isSaveOwed && !readFailed
    }

    /// The cache was emptied on purpose: the load's result is refused, and nothing is left for a held save to protect.
    mutating func abandoned() {
        generation &+= 1
        isInFlight = false
        isSaveOwed = false
        readFailed = false
    }
}
