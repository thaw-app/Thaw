//
//  ScratchDefaults.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import os
import Testing
@testable import Thaw

/// Throwaway settings suites, named by paths in the temporary folder so nothing lands in ~/Library/Preferences.
/// Removing is main actor only, since it posts a defaults change the app observes on the main thread.
@MainActor
enum ScratchDefaults {
    /// A new suite name for one test: a path in the temporary folder.
    static nonisolated func name(_ prefix: String) -> String {
        folder.appending(path: "\(prefix).\(UUID().uuidString)").path
    }

    private static nonisolated let folder: URL = {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ThawTestDefaults", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }()

    static func remove(_ name: String) {
        UserDefaults.standard.removePersistentDomain(forName: name)
        CFPreferencesAppSynchronize(name as CFString)
        try? FileManager.default.removeItem(atPath: name + ".plist")
    }

    /// The stores installStore(named:) replaced, most recent last.
    private static var replacedStores: [UserDefaults] = []

    /// The spacing stores installStore(named:) replaced, with their values, most recent last.
    private static var replacedSpacing: [(store: SystemSpacingStore, values: ScratchSpacingValues?)] = []

    /// The icon libraries installStore(named:) replaced, each with the scratch folder put in its place, most recent last.
    private static var replacedIconLibraries: [(library: IconLibrary, scratchFolder: URL)] = []

    /// The menu bar spacing of the innermost scratch store, or nil outside one. Starts unset,
    /// as on a Mac whose spacing was never changed.
    private(set) static var spacingValues: ScratchSpacingValues?

    /// Points Defaults at the suite name, the menu bar spacing at new scratch values and the icon
    /// library at an empty folder, so a test never changes the user's spacing or sees their icons. On the main actor, since pointing Defaults
    /// somewhere new registers defaults, which the app observes there.
    static func installStore(named name: String) throws {
        guard let store = UserDefaults(suiteName: name) else {
            throw CocoaError(.featureUnsupported)
        }
        replacedStores.append(Defaults.store)
        Defaults.store = store
        let values = ScratchSpacingValues()
        replacedSpacing.append((SystemSpacingStore.current, spacingValues))
        spacingValues = values
        SystemSpacingStore.current = values.store
        let icons = FileManager.default.temporaryDirectory.appending(path: "ThawTestIcons/\(UUID().uuidString)", directoryHint: .isDirectory)
        replacedIconLibraries.append((IconLibrary.shared, icons))
        IconLibrary.shared = IconLibrary(directory: icons) { try FileManager.default.removeItem(at: $0) }
    }

    /// Puts back the stores installStore(named:) replaced and deletes the suite.
    static func restoreStore(removing name: String) {
        if let previous = replacedStores.popLast() {
            Defaults.store = previous
        }
        if let previous = replacedSpacing.popLast() {
            SystemSpacingStore.current = previous.store
            spacingValues = previous.values
        }
        if let previous = replacedIconLibraries.popLast() {
            IconLibrary.shared = previous.library
            try? FileManager.default.removeItem(at: previous.scratchFolder)
        }
        remove(name)
    }

    /// Runs body with Defaults reading and writing a throwaway suite, then
    /// puts the real store back and deletes the suite.
    static func withStore(named prefix: String, _ body: (UserDefaults) throws -> Void) throws {
        let name = name(prefix)
        try installStore(named: name)
        defer { restoreStore(removing: name) }
        try body(Defaults.store)
    }
}

/// Menu bar spacing for one test, in memory: what SystemSpacingStore.current reads and writes
/// while a scratch store is installed, and what each spacing manager made then keeps.
final nonisolated class ScratchSpacingValues: Sendable {
    private let values = OSAllocatedUnfairLock<[String: Int]>(initialState: [:])

    subscript(key: String) -> Int? {
        get { values.withLock { $0[key] } }
        set { values.withLock { $0[key] = newValue } }
    }

    var store: SystemSpacingStore {
        SystemSpacingStore(read: { self[$0] }, write: { key, value in self[key] = value })
    }
}

/// Lets one scratch-store test at a time hold Defaults.store, from install to
/// restore. The trait awaits between those steps, so without it a test in
/// another suite could install its own store in between.
private actor ScratchDefaultsGate {
    static let shared = ScratchDefaultsGate()

    private var isHeld = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func acquire() async {
        guard isHeld else {
            isHeld = true
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        if waiters.isEmpty {
            isHeld = false
        } else {
            waiters.removeFirst().resume()
        }
    }
}

/// Points Defaults at a throwaway suite for each test it covers, then puts the
/// previous store back and deletes the suite. Defaults.store is one global, so
/// tests using this trait run one at a time, across suites too. Profile managers
/// made during the test, including an AppState's, keep profiles in a throwaway folder,
/// and spacing managers made then read and write scratch values (ScratchDefaults.spacingValues).
nonisolated struct ScratchDefaultsTrait: TestTrait, SuiteTrait, TestScoping {
    var isRecursive: Bool {
        true
    }

    /// Covers a whole test rather than its one case, since a time limit starts with the case and would
    /// count the wait for the store. Parameterized tests take a store for each case.
    func scopeProvider(for test: Test, testCase: Test.Case?) -> Self? {
        guard !test.isSuite, test.isParameterized == (testCase != nil) else { return nil }
        return self
    }

    func provideScope(
        for test: Test,
        testCase _: Test.Case?,
        performing function: @concurrent @Sendable () async throws -> Void
    ) async throws {
        let name = ScratchDefaults.name(String(test.name.filter { $0.isLetter || $0.isNumber }))
        let gate = ScratchDefaultsGate.shared
        await gate.acquire()
        do {
            try await ScratchDefaults.installStore(named: name)
        } catch {
            await gate.release()
            throw error
        }
        let profiles = FileManager.default.temporaryDirectory
            .appending(path: "ThawTestProfiles/\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: profiles) }
        do {
            try await ProfileManager.$directoryOverride.withValue(profiles) {
                try await function()
            }
        } catch {
            await ScratchDefaults.restoreStore(removing: name)
            await gate.release()
            throw error
        }
        await ScratchDefaults.restoreStore(removing: name)
        await gate.release()
    }
}

extension Trait where Self == ScratchDefaultsTrait {
    /// Runs each test against a throwaway Defaults.store.
    static var scratchDefaults: Self {
        Self()
    }
}

/// A folder path of a test's own, with anything at it deleted when the test lets go of it, failed or not. Nothing is
/// created there. Keep it in a property of the suite, which lives until the test ends.
final nonisolated class ScratchFolder: Sendable {
    let url: URL

    init(_ prefix: String) {
        url = URL(filePath: ScratchDefaults.name(prefix), directoryHint: .isDirectory)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
    }
}

/// Runs body with SettingsURIHandler announcing changes on a private center,
/// so the live settings models never hear a test's writes.
@MainActor
func withPrivateSettingsChangeCenter(_ body: () throws -> Void) rethrows {
    let previousCenter = SettingsURIHandler.settingsChangeNotificationCenter
    SettingsURIHandler.settingsChangeNotificationCenter = NotificationCenter()
    defer { SettingsURIHandler.settingsChangeNotificationCenter = previousCenter }
    try body()
}

/// Runs body with settings announcements going to a private center, returning what was announced.
@MainActor
func settingsAnnouncements(_ body: () -> Void) -> [[AnyHashable: Any]] {
    var received: [[AnyHashable: Any]] = []
    withPrivateSettingsChangeCenter {
        let center = SettingsURIHandler.settingsChangeNotificationCenter
        let token = center.addObserver(forName: .settingsDidChangeViaURI, object: nil, queue: nil) { note in
            received.append(note.userInfo ?? [:])
        }
        body()
        center.removeObserver(token)
    }
    return received
}

/// Throwaway suites made for one test, removed when the test lets go of them.
@MainActor
final class ScratchSuites {
    private let prefix: String
    private var names = [String]()

    init(prefix: String) {
        self.prefix = prefix
    }

    isolated deinit {
        names.forEach(ScratchDefaults.remove)
    }

    func make() -> UserDefaults? {
        let name = ScratchDefaults.name(prefix)
        names.append(name)
        return UserDefaults(suiteName: name)
    }

    /// A new suite with its name, for reading back only what was written through persistentDomain(forName:).
    func makeNamed() throws -> (defaults: UserDefaults, name: String) {
        let defaults = try #require(make())
        return (defaults, try #require(names.last))
    }
}
