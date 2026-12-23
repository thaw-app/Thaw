//
//  ConcealmentTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import Testing
@testable import Thaw

/// A capture of a hidden item is written to disk, so the next launch shows it without a reveal.
@Suite("Concealed capture persistence")
struct ConcealedCapturePersistenceTests {
    private static func tag(_ bundle: String) -> MenuBarItemTag {
        MenuBarItemTag(namespace: .string(bundle), title: "Item-0", instanceIndex: 0)
    }

    private let hidden = tag("com.example.hidden")
    private let visible = tag("com.example.visible")

    @Test("A pass that changed a hidden item's image is saved")
    func hiddenChangeSaves() {
        #expect(ConcealedCapturePersistence.shouldSave(
            capturedTags: [visible, hidden], concealedIdentifiers: [hidden.tagIdentifier], imageChanged: { _ in true }
        ))
    }

    @Test("A pass that changed only visible items is not saved, since the live loop refreshes those")
    func visibleChangeDoesNotSave() {
        #expect(!ConcealedCapturePersistence.shouldSave(
            capturedTags: [visible], concealedIdentifiers: [hidden.tagIdentifier], imageChanged: { _ in true }
        ))
    }

    @Test("A pass that changed nothing is not saved")
    func noChangeDoesNotSave() {
        #expect(!ConcealedCapturePersistence.shouldSave(
            capturedTags: [visible, hidden], concealedIdentifiers: [hidden.tagIdentifier], imageChanged: { _ in false }
        ))
    }

    @Test("A hidden item matches by identity, whatever its window ID")
    func matchesIgnoringWindowID() {
        let live = MenuBarItemTag(namespace: .string("com.example.hidden"), title: "Item-0", windowID: 42, instanceIndex: 0)
        #expect(ConcealedCapturePersistence.shouldSave(
            capturedTags: [live], concealedIdentifiers: [hidden.tagIdentifier], imageChanged: { _ in true }
        ))
    }

    @Test("Only hidden items' images are compared, since a comparison can read pixels")
    func comparesOnlyHiddenItems() {
        var compared: [MenuBarItemTag] = []

        _ = ConcealedCapturePersistence.shouldSave(
            capturedTags: [visible, hidden], concealedIdentifiers: [hidden.tagIdentifier],
            imageChanged: { compared.append($0); return false }
        )

        #expect(compared == [hidden])
    }

    @Test("With nothing hidden no image is compared")
    func nothingHiddenComparesNothing() {
        var comparisons = 0

        let saves = ConcealedCapturePersistence.shouldSave(
            capturedTags: [visible, hidden], concealedIdentifiers: [],
            imageChanged: { _ in comparisons += 1; return true }
        )

        #expect(!saves)
        #expect(comparisons == 0)
    }

    @Test("An item hidden now keeps its saved picture for the stable age, though it was saved while visible")
    func hiddenNowAgesAsStable() {
        let loaded = ConcealedCapturePersistence.loadClassifications(
            [hidden.tagIdentifier: .occasional, visible.tagIdentifier: .occasional],
            hiddenIdentifiers: [hidden.tagIdentifier]
        )
        #expect(loaded[hidden.tagIdentifier] == .stable)
        #expect(loaded[visible.tagIdentifier] == .occasional)
    }

    @Test("An item hidden now with no volatility record still ages as stable")
    func hiddenNowWithoutRecordAgesAsStable() {
        let loaded = ConcealedCapturePersistence.loadClassifications([:], hiddenIdentifiers: [hidden.tagIdentifier])
        #expect(loaded[hidden.tagIdentifier] == .stable)
    }

    @Test("A hidden canonical identifier overrides a live volatility record stored under a raw alias")
    func hiddenCanonicalOverridesRawAliasLiveVolatility() {
        let bundle = "com.bjango.istatmenus-setapp.status"
        let rawAlias = "\(bundle):CPU 42%"
        let canonical = "\(bundle):CPU #%"
        let loaded = ConcealedCapturePersistence.loadClassifications(
            [rawAlias: .live, visible.tagIdentifier: .live],
            hiddenIdentifiers: [canonical]
        )
        #expect(loaded[rawAlias] == .stable)
        #expect(loaded[canonical] == .stable)
        #expect(loaded[visible.tagIdentifier] == .live)
    }

    @Test("Cold start with an empty itemCache still finds hidden items via the operational section controller")
    func coldStartUsesOperationalSectionController() {
        let fromOrder = Self.tag("com.example.ordered")
        let fromSnapshot = Self.tag("com.example.snapshot")
        let fromCandidate = Self.tag("com.example.assigned")
        let overflowed = Self.tag("com.example.overflow")
        let assignments: [String: MenuBarSectionName] = [
            fromOrder.tagIdentifier: .hidden,
            fromSnapshot.tagIdentifier: .alwaysHidden,
            fromCandidate.tagIdentifier: .hidden,
            visible.tagIdentifier: .visible,
            overflowed.tagIdentifier: .visible,
        ]
        let membership = ConcealedCapturePersistence.SectionMembership(
            itemCache: MenuBarItemCache(displayID: nil),
            usesSectionController: true,
            sectionItemOrder: [.hidden: [fromOrder.tagIdentifier], .visible: [visible.tagIdentifier]],
            assignedSnapshotTags: [fromSnapshot],
            overflowHiddenIdentifiers: [overflowed.tagIdentifier],
            authoredSection: { assignments[$0] ?? .visible },
            savedSectionOrder: [:]
        )

        let result = ConcealedCapturePersistence.hiddenIdentifiers(
            in: membership,
            candidateIdentifiers: [fromCandidate.tagIdentifier, visible.tagIdentifier]
        )

        #expect(result == [
            fromOrder.tagIdentifier,
            fromSnapshot.tagIdentifier,
            fromCandidate.tagIdentifier,
            overflowed.tagIdentifier,
        ])
    }

    @Test("An item moved back to visible is not treated as concealed even while itemCache is stale")
    func movedToVisibleOverridesStaleItemCache() {
        var staleCache = MenuBarItemCache(displayID: 1)
        staleCache[.hidden] = [
            ItemsFixture.item("Item-0", tag: visible, x: 500, windowID: 10),
            ItemsFixture.item("Item-0", tag: hidden, x: 520, windowID: 11),
        ]

        let assignments: [String: MenuBarSectionName] = [
            visible.tagIdentifier: .visible,
            hidden.tagIdentifier: .hidden,
        ]
        let membership = ConcealedCapturePersistence.SectionMembership(
            itemCache: staleCache,
            usesSectionController: true,
            sectionItemOrder: [.hidden: [visible.tagIdentifier, hidden.tagIdentifier]],
            assignedSnapshotTags: [visible, hidden],
            overflowHiddenIdentifiers: [],
            authoredSection: { assignments[$0] ?? .visible },
            savedSectionOrder: [:]
        )

        let result = ConcealedCapturePersistence.hiddenIdentifiers(
            in: membership,
            candidateIdentifiers: [visible.tagIdentifier, hidden.tagIdentifier]
        )

        #expect(result == [hidden.tagIdentifier])
    }

    @Test("Canonical visible assignment takes precedence over a raw-alias hidden assignment")
    func canonicalVisibleOverridesRawAliasHidden() {
        let bundle = "com.bjango.istatmenus-setapp.status"
        let rawAlias = "\(bundle):CPU 42%"
        let canonical = "\(bundle):CPU #%"
        let membership = ConcealedCapturePersistence.SectionMembership(
            itemCache: MenuBarItemCache(displayID: nil),
            usesSectionController: true,
            sectionItemOrder: [.hidden: [rawAlias]],
            assignedSnapshotTags: [],
            overflowHiddenIdentifiers: [],
            authoredSection: { $0 == canonical ? .visible : .hidden },
            savedSectionOrder: [:]
        )
        #expect(ConcealedCapturePersistence.hiddenIdentifiers(in: membership, candidateIdentifiers: [rawAlias]).isEmpty)
    }

    @Test("When the section controller is inert, empty itemCache falls back to savedSectionOrder and populated itemCache wins")
    func inertControllerColdStartAndPopulatedCache() {
        let emptyMembership = ConcealedCapturePersistence.SectionMembership(
            itemCache: MenuBarItemCache(displayID: nil),
            usesSectionController: false,
            sectionItemOrder: [:],
            assignedSnapshotTags: [],
            overflowHiddenIdentifiers: [],
            authoredSection: { _ in .visible },
            savedSectionOrder: [
                MenuBarSectionName.hidden.rawValue: [hidden.tagIdentifier],
                MenuBarSectionName.visible.rawValue: [visible.tagIdentifier],
            ]
        )
        #expect(ConcealedCapturePersistence.hiddenIdentifiers(in: emptyMembership) == [hidden.tagIdentifier])

        var populated = MenuBarItemCache(displayID: 1)
        populated[.visible] = [ItemsFixture.item("Item-0", tag: visible, x: 500, windowID: 12)]
        let populatedMembership = ConcealedCapturePersistence.SectionMembership(
            itemCache: populated,
            usesSectionController: false,
            sectionItemOrder: [:],
            assignedSnapshotTags: [],
            overflowHiddenIdentifiers: [],
            authoredSection: { _ in .visible },
            savedSectionOrder: [MenuBarSectionName.hidden.rawValue: [hidden.tagIdentifier]]
        )
        #expect(ConcealedCapturePersistence.hiddenIdentifiers(in: populatedMembership).isEmpty)
    }
}

@Suite("Image cache cold-start hidden TTL", .scratchDefaults)
@MainActor
struct MenuBarItemImageCacheHiddenTTLTests {
    private static func tag(_ bundle: String, _ title: String) -> MenuBarItemTag {
        MenuBarItemTag(namespace: .string(bundle), title: title, windowID: nil, instanceIndex: 0)
    }

    private static func capture() throws -> MenuBarItemGlyphCapture {
        try ItemsFixture.glyph(width: 10, height: 10, scale: 2, color: CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    }

    private static func makeAppState(authored: [String: MenuBarSectionName]) -> AppState {
        let appState = AppState()
        let controller = RecordingSectionController()
        controller.authoredSections = authored
        appState.menuBarManager.sectionController = controller
        return appState
    }

    @Test("Cold-start disk load keeps an unflagged hidden item past the unclassified TTL")
    func coldStartDiskLoadKeepsVisibleSavedHiddenItemPastShortTTL() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: ScratchDefaults.name("ColdStartHiddenTTL"), directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let queue = DispatchQueue(label: "ColdStartHiddenTTL")
        let store = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, queue: queue)
        let hiddenTag = Self.tag("com.example.cloud", "Account")
        let visibleTag = Self.tag("com.example.live", "Live")
        try store.enqueueSave([hiddenTag: Self.capture(), visibleTag: Self.capture()], concealedIdentifiers: [])
        queue.sync {}

        let appState = Self.makeAppState(authored: [hiddenTag.tagIdentifier: .hidden, visibleTag.tagIdentifier: .visible])
        let cache = MenuBarItemImageCache(diskStore: store)
        cache.appState = appState

        let saved = try #require(store.readSaveFile())
        let aged = MenuBarItemImageCacheDiskStore.SaveFileContents(entries: saved.entries, age: 420, isLegacyJSON: false)
        let classifications = cache.diskLoadClassifications(for: aged.entries.keys)
        let decoded = try #require(cache.decodeGapFill(aged, classifications: classifications, occupiedIdentifiers: []))

        #expect(decoded.images[hiddenTag] != nil)
        #expect(decoded.images[visibleTag] == nil)
        #expect(decoded.expiredCount == 1)
    }

    @Test("decodeGapFill lets canonical stable classification beat a raw-key live volatility entry")
    func decodeGapFillCanonicalStableBeatsRawLive() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: ScratchDefaults.name("CanonicalStableWins"), directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let queue = DispatchQueue(label: "CanonicalStableWins")
        let store = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, queue: queue)
        let rawKey = "com.bjango.istatmenus-setapp.status:CPU 42%"
        let canonicalKey = MenuBarItemTag.canonicalPersistentIdentifier(rawKey)
        let png = try #require(Self.capture().cgImage.pngData())
        let aged = MenuBarItemImageCacheDiskStore.SaveFileContents(
            entries: [rawKey: ["png": png, "scale": 2.0]],
            age: 420,
            isLegacyJSON: false
        )
        let cache = MenuBarItemImageCache(diskStore: store)
        let decoded = try #require(cache.decodeGapFill(
            aged,
            classifications: [rawKey: .live, canonicalKey: .stable],
            occupiedIdentifiers: []
        ))
        #expect(decoded.images.count == 1)
        #expect(decoded.expiredCount == 0)
    }

    @Test("saveToDiskIfPopulatedAndLand skips writing an empty unloaded cache")
    func saveOnQuitSkipsEmptyCache() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: ScratchDefaults.name("SaveOnQuitEmpty"), directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let queue = DispatchQueue(label: "SaveOnQuitEmpty")
        let store = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, queue: queue)
        let url = try #require(store.cacheFileURL)
        let cache = MenuBarItemImageCache(diskStore: store)

        await cache.saveToDiskIfPopulatedAndLand()
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test("saveToDiskIfPopulatedAndLand merges disk-only entries after idle trim and stamps concealed flags")
    func saveOnQuitMergesAfterIdleTrimAndStampsConcealed() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: ScratchDefaults.name("SaveOnQuitTrimMerge"), directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let queue = DispatchQueue(label: "SaveOnQuitTrimMerge")
        let store = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, queue: queue)
        let diskOnlyTag = Self.tag("com.example.diskonly", "DiskOnly")
        let survivorTag = Self.tag("com.example.survivor", "Survivor")
        let visibleTag = Self.tag("com.example.visible", "Visible")
        try store.enqueueSave(
            [diskOnlyTag: Self.capture(), survivorTag: Self.capture(), visibleTag: Self.capture()],
            concealedIdentifiers: [diskOnlyTag.tagIdentifier]
        )
        queue.sync {}

        let appState = Self.makeAppState(authored: [
            diskOnlyTag.tagIdentifier: .hidden,
            survivorTag.tagIdentifier: .hidden,
            visibleTag.tagIdentifier: .visible,
        ])
        // Simulate post-idle-trim state: hasLoadedFromDisk == false while a concealed survivor remains in memory.
        let cache = MenuBarItemImageCache(diskStore: store)
        cache.appState = appState
        try cache.mergeDiskCaptures([survivorTag: Self.capture()])

        await cache.saveToDiskIfPopulatedAndLand(timeout: nil)
        let saved = try #require(store.readSaveFile())
        #expect(saved.entries[diskOnlyTag.tagIdentifier]?["concealed"] as? Bool == true)
        #expect(saved.entries[survivorTag.tagIdentifier]?["concealed"] as? Bool == true)
        #expect(saved.entries[visibleTag.tagIdentifier]?["concealed"] as? Bool == nil)
    }

    @Test("saveToDiskIfPopulatedAndLand re-merges disk entries if an idle trim invalidates the load mid-wait")
    func saveOnQuitRecoversFromConcurrentTrimInvalidation() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: ScratchDefaults.name("SaveOnQuitConcurrentTrim"), directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let queue = DispatchQueue(label: "SaveOnQuitConcurrentTrim")
        let store = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, queue: queue)
        let diskOnlyTag = Self.tag("com.example.diskonly", "DiskOnly")
        let survivorTag = Self.tag("com.example.survivor", "Survivor")
        try store.enqueueSave([diskOnlyTag: Self.capture(), survivorTag: Self.capture()], concealedIdentifiers: [diskOnlyTag.tagIdentifier])
        queue.sync {}

        let appState = Self.makeAppState(authored: [diskOnlyTag.tagIdentifier: .hidden, survivorTag.tagIdentifier: .hidden])
        let cache = MenuBarItemImageCache(diskStore: store)
        cache.appState = appState
        try cache.mergeDiskCaptures([survivorTag: Self.capture()])

        queue.suspend()
        cache.loadFromDiskIfNeeded()
        let trim = Task { @MainActor in
            cache.hasLoadedFromDisk = false
            cache.invalidateDiskLoad()
            queue.resume()
        }
        await cache.saveToDiskIfPopulatedAndLand(timeout: nil)
        await trim.value

        let saved = try #require(store.readSaveFile())
        #expect(saved.entries[diskOnlyTag.tagIdentifier]?["concealed"] as? Bool == true)
        #expect(saved.entries[survivorTag.tagIdentifier]?["concealed"] as? Bool == true)
    }

    @Test("saveToDiskIfPopulatedAndLand creates a cache file when none exists on disk")
    func saveOnQuitWritesWhenFileAbsent() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: ScratchDefaults.name("SaveOnQuitAbsent"), directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let queue = DispatchQueue(label: "SaveOnQuitAbsent")
        let store = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, queue: queue)
        let hiddenTag = Self.tag("com.example.absent", "Hidden")
        let appState = Self.makeAppState(authored: [hiddenTag.tagIdentifier: .hidden])
        let cache = MenuBarItemImageCache(diskStore: store)
        cache.appState = appState
        try cache.mergeDiskCaptures([hiddenTag: Self.capture()])

        await cache.saveToDiskIfPopulatedAndLand(timeout: nil)
        let saved = try #require(store.readSaveFile())
        #expect(saved.entries[hiddenTag.tagIdentifier]?["concealed"] as? Bool == true)
    }

    @Test("saveToDiskIfPopulatedAndLand leaves an unreadable cache file intact and recovers once readable")
    func saveOnQuitPreservesUnreadableFileAndRecovers() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: ScratchDefaults.name("SaveOnQuitReadFail"), directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let queue = DispatchQueue(label: "SaveOnQuitReadFail")
        let store = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, queue: queue)
        let url = try #require(store.cacheFileURL)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let contents = Data("locked".utf8)
        try contents.write(to: url)
        try Self.setReadable(false, url)

        let survivorTag = Self.tag("com.example.survivor", "Survivor")
        let appState = Self.makeAppState(authored: [survivorTag.tagIdentifier: .hidden])
        let cache = MenuBarItemImageCache(diskStore: store)
        cache.appState = appState
        try cache.mergeDiskCaptures([survivorTag: Self.capture()])

        await cache.saveToDiskIfPopulatedAndLand(timeout: nil)
        try Self.setReadable(true, url)
        #expect(try Data(contentsOf: url) == contents)

        // Once the file is replaced with a valid cache (or removed), a subsequent load and save succeeds.
        try FileManager.default.removeItem(at: url)
        cache.loadFromDiskIfNeeded()
        await cache.saveToDiskIfPopulatedAndLand(timeout: nil)
        let saved = try #require(store.readSaveFile())
        #expect(saved.entries[survivorTag.tagIdentifier]?["concealed"] as? Bool == true)
    }

    @Test("A failed disk load suppresses a held save rather than overwriting the file")
    func failedLoadSuppressesOwedSave() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: ScratchDefaults.name("FailedLoadOwedSave"), directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let queue = DispatchQueue(label: "FailedLoadOwedSave")
        let store = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, queue: queue)
        let url = try #require(store.cacheFileURL)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let contents = Data("locked".utf8)
        try contents.write(to: url)
        try Self.setReadable(false, url)

        let tag = Self.tag("com.example.owed", "Owed")
        let appState = Self.makeAppState(authored: [tag.tagIdentifier: .hidden])
        let cache = MenuBarItemImageCache(diskStore: store)
        cache.appState = appState
        try cache.mergeDiskCaptures([tag: Self.capture()])

        queue.suspend()
        cache.loadFromDiskIfNeeded()
        cache.saveToDisk()
        queue.resume()
        await cache.saveToDiskIfPopulatedAndLand(timeout: nil)
        try Self.setReadable(true, url)
        #expect(try Data(contentsOf: url) == contents)
    }

    private static func setReadable(_ readable: Bool, _ url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: readable ? 0o600 : 0], ofItemAtPath: url.path)
    }

    @Test("A damaged cache file is replaced by the next save", arguments: [
        "not-a-valid-plist",
        #"<plist version="1.0"><dict><key>images</key><dict/></dict></plist>"#,
    ])
    func damagedFileIsReplaced(contents: String) async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: ScratchDefaults.name("DamagedCache"), directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, queue: DispatchQueue(label: "DamagedCache"))
        let url = try #require(store.cacheFileURL)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(contents.utf8).write(to: url)

        let tag = Self.tag("com.example.damaged", "Damaged")
        let appState = Self.makeAppState(authored: [tag.tagIdentifier: .hidden])
        let cache = MenuBarItemImageCache(diskStore: store)
        cache.appState = appState
        try cache.mergeDiskCaptures([tag: Self.capture()])

        await cache.saveToDiskIfPopulatedAndLand(timeout: nil)
        let saved = try #require(store.readSaveFile())
        #expect(saved.entries[tag.tagIdentifier] != nil)
    }

    @Test("saveToDiskIfPopulatedAndLand honors its timeout when the disk queue is stalled")
    func saveOnQuitHonorsTimeoutWhenQueueStalled() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: ScratchDefaults.name("SaveOnQuitTimeout"), directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }
        let queue = DispatchQueue(label: "SaveOnQuitTimeout")
        let store = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, queue: queue)
        let url = try #require(store.cacheFileURL)
        let tag = Self.tag("com.example.slow", "Slow")
        let appState = Self.makeAppState(authored: [tag.tagIdentifier: .hidden])
        let cache = MenuBarItemImageCache(diskStore: store)
        cache.appState = appState
        try cache.mergeDiskCaptures([tag: Self.capture()])

        queue.suspend()
        await cache.saveToDiskIfPopulatedAndLand(timeout: .milliseconds(50))
        // Returned while the disk queue is still suspended; resume and drain before cleaning up.
        #expect(!FileManager.default.fileExists(atPath: url.path))
        queue.resume()
        await cache.saveToDiskIfPopulatedAndLand(timeout: nil)
        #expect(FileManager.default.fileExists(atPath: url.path))
    }

    @Test("saveToDiskAndWait during an in-flight expired-file load keeps the newly written snapshot")
    func saveToDiskAndWaitSerializesWithExpiredBackgroundLoad() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: ScratchDefaults.name("SaveSyncExpiredRace"), directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: directory) }

        let queue = DispatchQueue(label: "SaveSyncExpiredRace")
        let oldDate = Date(timeIntervalSinceNow: -(MenuBarItemImageCacheDiskStore.stableCacheAgeSeconds + 3600))
        let oldStore = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, now: { oldDate }, queue: queue)
        let staleTag = Self.tag("com.example.stale", "Stale")
        try oldStore.enqueueSave([staleTag: Self.capture()], concealedIdentifiers: [staleTag.tagIdentifier])
        queue.sync {}

        let store = MenuBarItemImageCacheDiskStore(cachesDirectory: directory, queue: queue)
        let liveTag = Self.tag("com.example.live", "Live")
        let appState = Self.makeAppState(authored: [liveTag.tagIdentifier: .hidden])
        let cache = MenuBarItemImageCache(diskStore: store)
        cache.appState = appState
        try cache.mergeDiskCaptures([liveTag: Self.capture()])

        cache.loadFromDiskIfNeeded()
        cache.saveToDiskAndWait()
        queue.sync {}

        let saved = try #require(store.readSaveFile())
        #expect(saved.entries[liveTag.tagIdentifier]?["concealed"] as? Bool == true)
        #expect(saved.entries[staleTag.tagIdentifier] == nil)
    }
}

@Suite("Concealed order guard")
struct ConcealedOrderGuardTests {
    /// The table from the report: a Hidden re-space renumbered WiFi, Thaw Space and Widgets past the
    /// Always Hidden divider (439), and the next launch read them as Always Hidden.
    private let before = ["flux": 429, "wifi": 322, "space": 321, "widgets": 295, "passwords": 300, "alwaysHiddenDivider": 439]
    private let after = ["flux": 953, "wifi": 853, "space": 753, "widgets": 453, "passwords": 153, "alwaysHiddenDivider": 439]

    @Test("A write that renumbers another section's items is undone, members included")
    func undoesCrossSectionWrite() throws {
        let restored = try #require(ConcealedOrderGuard.rollback(
            changed: ["flux", "wifi", "space", "widgets", "passwords"],
            memberKeys: ["flux", "passwords"],
            before: before,
            current: after
        ))
        #expect(restored == before)
    }

    @Test("A write that changes only the section's own items stands")
    func keepsMemberOnlyWrite() {
        #expect(ConcealedOrderGuard.rollback(
            changed: ["flux", "passwords"],
            memberKeys: ["flux", "passwords"],
            before: before,
            current: after
        ) == nil)
    }

    @Test("An empty write needs nothing undone")
    func ignoresEmptyWrite() {
        #expect(ConcealedOrderGuard.rollback(changed: [], memberKeys: ["flux"], before: before, current: before) == nil)
    }

    @Test("Undoing keeps keys the write didn't touch as they are now, and removes keys it added")
    func restoresOnlyChangedKeys() throws {
        let current = ["flux": 953, "wifi": 853, "clock": 10, "added": 77]
        let restored = try #require(ConcealedOrderGuard.rollback(
            changed: ["flux", "wifi", "added"],
            memberKeys: ["flux"],
            before: ["flux": 429, "wifi": 322, "clock": 12],
            current: current
        ))
        #expect(restored == ["flux": 429, "wifi": 322, "clock": 10])
    }
}

/// The concealment sets hold canonical keys, so a raw identifier must be canonicalized before the lookup.
@Suite("Item concealment")
struct ItemConcealmentTests {
    private let bundle = "com.bjango.istatmenus-setapp.status"

    @Test("An item whose title ticks is found under its canonical key")
    func dynamicTitleMatchesCanonicalKey() {
        let concealed: Set = ["\(bundle):CPU #%"]
        #expect(ItemConcealment.isConcealed("\(bundle):CPU 42%", in: concealed))
        #expect(ItemConcealment.isConcealed("\(bundle):CPU 43%", in: concealed))
    }

    @Test("An item outside the set is not concealed")
    func otherItemIsNotConcealed() {
        let concealed: Set = ["\(bundle):CPU #%"]
        #expect(!ItemConcealment.isConcealed("com.example.App:Item-0", in: concealed))
        #expect(!ItemConcealment.isConcealed("\(bundle):CPU 42%", in: []))
    }

    @Test("A plain identifier matches itself")
    func plainIdentifierMatches() {
        #expect(ItemConcealment.isConcealed("com.example.App:Item-0", in: ["com.example.App:Item-0"]))
    }
}
