//
//  MenuBarItemImageCache+Disk.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel
import ThawConcurrency

extension MenuBarItemImageCache {
    // MARK: Disk Persistence

    /// Persists what is currently trusted for a faster restart. The file,
    /// its format, and the save queue live on MenuBarItemImageCacheDiskStore.
    func saveToDisk() {
        saveToDisk(concealedIdentifiers: appState.map { persistedIdentifiers(in: $0, candidateIdentifiers: capturesByTag.keys.map(\.tagIdentifier)) } ?? [])
    }

    /// Adds every item of an app with several, whose icons look alike, and every item overflow conceals or keeps drawn.
    /// Once overflow has the app switched off, nothing is drawn to photograph.
    func persistedIdentifiers(in appState: AppState, candidateIdentifiers: some Sequence<String> = EmptyCollection<String>()) -> Set<String> {
        let overflow = appState.itemManager.overflowKeptForPictures()
            .union(appState.menuBarManager.sectionController.overflowHiddenIdentifiers.map(MenuBarItemTag.canonicalPersistentIdentifier))
        return concealedIdentifiers(in: appState, candidateIdentifiers: candidateIdentifiers).union(lookAlikeIdentifiers(in: appState)).union(overflow)
    }

    /// The saved order counts items macOS folded out of the inventory. Apple's and Thaw's items are left out.
    func lookAlikeIdentifiers(in appState: AppState) -> Set<String> {
        let cached = MenuBarSection.Name.allCases.flatMap { appState.itemInventory.itemCache[$0] }.map(\.tag.tagIdentifier)
        let retired = appState.itemManager.retiredItemNames
        let recorded = appState.itemManager.savedSectionOrder.values.joined().map(MenuBarItemTag.canonicalPersistentIdentifier).filter { !retired.contains($0) }
        let byApp = Dictionary(grouping: Set(cached + recorded)) { FoldedAbsentees.namespace(of: $0) }
        return Set(byApp.filter { FoldedAbsentees.isMovable(namespace: $0.key) && $0.value.count > 1 }.values.joined())
    }

    private func saveToDisk(concealedIdentifiers: Set<String>) {
        guard !capturesByTag.isEmpty else { return }
        // A load in flight has not merged the file's pictures yet; saving now would drop them from disk.
        // After a read failure, leave the existing file intact rather than replacing it with partial captures.
        guard !diskLoad.holdsSave(), !diskLoad.readFailed else { return }

        diskStore.enqueueSave(
            Self.diskPersistableCaptures(
                capturesByTag: capturesByTag,
                accessTimestamps: accessTimestamps
            ),
            concealedIdentifiers: concealedIdentifiers
        )
    }

    /// Commits a pass, then saves when it changed a hidden item's image, which only a reveal can capture again.
    func commitRecapturePassSavingConcealed(
        _ pass: CapturePass,
        admission: CapturePublicationAdmission,
        ignoreRecentMove: Bool,
        appState: AppState
    ) -> Bool {
        let before = capturesByTag
        let didChange = commitRecapturePass(pass, admission: admission, ignoreRecentMove: ignoreRecentMove, appState: appState)
        guard didChange else { return false }
        let candidates = Set(capturesByTag.keys.map(\.tagIdentifier)).union(pass.captured.keys.map(\.tagIdentifier))
        let concealed = concealedIdentifiers(in: appState, candidateIdentifiers: candidates)
        let persisted = persistedIdentifiers(in: appState, candidateIdentifiers: candidates).subtracting(concealed)
        let after = capturesByTag
        let shouldSave = ConcealedCapturePersistence.shouldSave(capturedTags: pass.captured.keys, concealedIdentifiers: concealed) {
            !MenuBarItemGlyphCapture.isVisuallyEqual(before[$0], after[$0])
        }
        // Saved at once only for a first picture; live updates wait for the next save.
        let firstPersisted = pass.captured.keys.contains { before[$0] == nil && persisted.contains($0.tagIdentifier) }
        if shouldSave || firstPersisted {
            saveToDisk(concealedIdentifiers: concealed.union(persisted))
        }
        return didChange
    }

    /// Canonical tag identifiers currently outside the visible section, keyed as the disk file keys them.
    /// Reads the section controller when operational so cold-start loads and saves still know hidden items
    /// before the first AX walk populates itemCache.
    func concealedIdentifiers(
        in appState: AppState,
        candidateIdentifiers: some Sequence<String> = EmptyCollection<String>()
    ) -> Set<String> {
        let controller = appState.menuBarManager.sectionController
        let membership = ConcealedCapturePersistence.SectionMembership(
            itemCache: appState.itemInventory.itemCache,
            usesSectionController: controller.isOperational,
            sectionItemOrder: controller.sectionItemOrder,
            assignedSnapshotTags: controller.assignedSnapshotTags,
            overflowHiddenIdentifiers: controller.overflowHiddenIdentifiers,
            authoredSection: { controller.authoredSection(for: $0) },
            savedSectionOrder: appState.itemManager.savedSectionOrder
        )
        return ConcealedCapturePersistence.hiddenIdentifiers(in: membership, candidateIdentifiers: candidateIdentifiers)
    }

    /// Volatility for a disk load, with every item hidden now aged as stable.
    func diskLoadClassifications(
        for candidateIdentifiers: some Sequence<String> = EmptyCollection<String>()
    ) -> [String: MenuBarItemVolatilityIndex.Volatility] {
        let hidden = appState.map { concealedIdentifiers(in: $0, candidateIdentifiers: candidateIdentifiers) } ?? []
        return ConcealedCapturePersistence.loadClassifications(
            volatilityIndex.classificationsByKey(),
            hiddenIdentifiers: hidden
        )
    }

    /// Saves and blocks until the file is written: restartSelf exits before a background save gets its turn.
    /// Loads the file first when it was never read, so the save keeps its pictures.
    @MainActor
    func saveToDiskAndWait() {
        if !hasLoadedFromDisk || diskLoad.readFailed || diskLoad.isInFlight {
            invalidateDiskLoad()
            loadFromDiskNow()
        }
        saveToDisk()
        diskStore.waitForQueuedSaves()
    }

    /// Saves and returns once the file holds the pictures, for the settings process that reads it.
    /// A load in flight would hold the save, so each load and the save it owes go first.
    @MainActor
    func saveToDiskAndLand() async {
        while diskLoad.isInFlight, let load = diskLoadTask {
            await load.value
            finishDiskLoad(load)
        }
        saveToDisk()
        await diskStore.queuedSavesLanded()
    }

    /// Persists live captures on normal quit when the cache holds pictures or a disk load is in flight,
    /// cancelling idle trim and revalidating disk-load state across suspensions. Bounded so termination never stalls.
    @MainActor
    func saveToDiskIfPopulatedAndLand(timeout: Duration? = .milliseconds(400)) async {
        idleTrimTask?.cancel()
        idleTrimTask = nil
        guard !capturesByTag.isEmpty || diskLoad.isInFlight else { return }
        guard let timeout else {
            await savePopulatedAndLand()
            return
        }
        _ = try? await withAbandoningTimeout(timeout) { [weak self] in
            await self?.savePopulatedAndLand()
        }
    }

    @MainActor
    private func savePopulatedAndLand() async {
        idleTrimTask?.cancel()
        idleTrimTask = nil
        while (!hasLoadedFromDisk && !diskLoad.readFailed) || diskLoad.isInFlight {
            guard !capturesByTag.isEmpty || diskLoad.isInFlight else { return }
            if !hasLoadedFromDisk, !diskLoad.isInFlight { loadFromDiskIfNeeded(priority: .userInitiated) }
            guard let load = diskLoadTask else { break }
            await load.value
            finishDiskLoad(load)
        }
        guard hasLoadedFromDisk, !diskLoad.readFailed, !capturesByTag.isEmpty else { return }
        saveToDisk()
        await diskStore.queuedSavesLanded()
    }

    /// Reads and merges the file on the calling thread, for a save that is about to replace it.
    @MainActor
    private func loadFromDiskNow() {
        hasLoadedFromDisk = true
        let result = diskStore.readSaveFileResultSync()
        switch result {
        case .absent:
            diskLoad.clearReadFailure()
            return
        case .failed:
            diskLoad.noteReadFailed(generation: diskLoad.generation)
            return
        case let .loaded(file):
            diskLoad.clearReadFailure()
            guard let decoded = decodeGapFill(
                file,
                classifications: diskLoadClassifications(for: file.entries.keys),
                occupiedIdentifiers: Set(capturesByTag.keys.map(\.tagIdentifier))
            ) else { return }
            mergeDiskCaptures(decoded.images)
        }
    }

    /// The tag a disk entry was saved under, or nil when its identifier names no item.
    /// A title can end in :<number> of its own, so the instance index comes from the entry, not the identifier.
    static nonisolated func diskEntryTag(identifier: String, instanceIndex: Int) -> MenuBarItemTag? {
        guard let (namespace, rest) = MenuBarItemTag.persistentIdentifierParts(identifier), !namespace.isEmpty else {
            return nil
        }
        var title = rest
        var index = 0
        let suffix = ":\(instanceIndex)"
        if instanceIndex > 0, title.hasSuffix(suffix) {
            title.removeLast(suffix.count)
            index = instanceIndex
        }
        guard !title.isEmpty else { return nil }
        return MenuBarItemTag(namespace: .string(namespace), title: title, windowID: nil, instanceIndex: index)
    }

    /// Loads cached images from disk the first time a consumer opens.
    ///
    /// Defers the decoded-CGImage resident cost from bootstrap to the first
    /// Thaw Bar / Search / layout-pane open. Subsequent calls are no-ops:
    /// once loaded, the images live in capturesByTag until the idle trim
    /// drops them. The trim re-arms this so a reopen reads disk again
    /// (gap-filling only, TTL applied) before the live capture path runs. A failed read re-arms it too.
    @MainActor
    func loadFromDiskIfNeeded(priority: TaskPriority = .background) {
        guard !hasLoadedFromDisk || (diskLoad.readFailed && !diskLoad.isInFlight) else { return }
        hasLoadedFromDisk = true
        loadFromDisk(priority: priority)
    }

    /// Loads cached images from disk.
    ///
    /// The load is tracked rather than fired and forgotten. It decodes on a
    /// background task and merges back on the main actor, and in between the
    /// cache can be emptied on purpose by a reset or by the idle trim that
    /// exists precisely to hand those pages back. A load in flight across
    /// either one would restore the images that were just released, so the
    /// task is held for cancellation and its merge is gated on the generation
    /// it started in.
    @MainActor
    private func loadFromDisk(priority: TaskPriority = .background) {
        diskLoadTask?.cancel()
        let generation = diskLoad.generation
        let urgent = priority >= .userInitiated
        let load = Task.detached(priority: priority) { [weak self] in
            guard let self else { return }
            let file: MenuBarItemImageCacheDiskStore.SaveFileContents
            switch await self.diskStore.readSaveFileResultAfterQueuedWork(urgent: urgent) {
            case .absent:
                return
            case .failed:
                guard !Task.isCancelled else { return }
                await MainActor.run { self.diskLoad.noteReadFailed(generation: generation) }
                return
            case let .loaded(loaded):
                file = loaded
            }
            let fileKeys = Array(file.entries.keys)

            let (classifications, occupiedIdentifiers) = await MainActor.run {
                (
                    self.diskLoadClassifications(for: fileKeys),
                    Set(self.capturesByTag.keys.map(\.tagIdentifier))
                )
            }
            guard !Task.isCancelled else { return }

            guard let decoded = self.decodeGapFill(
                file,
                classifications: classifications,
                occupiedIdentifiers: occupiedIdentifiers,
                isCancelled: { Task.isCancelled }
            ) else { return }

            if !decoded.images.isEmpty {
                let imagesToLoad = decoded.images
                let skipped = decoded.expiredCount
                await MainActor.run {
                    // A reset or an idle trim that landed while this task
                    // was decoding released these very pages on purpose.
                    // Restoring them here would undo that silently.
                    guard self.diskLoad.generation == generation else {
                        MenuBarItemImageCache.diagLog.debug(
                            "Discarding a disk load that finished after the cache was released"
                        )
                        return
                    }
                    let loadedCount = self.mergeDiskCaptures(imagesToLoad)
                    MenuBarItemImageCache.diagLog.debug(
                        "Loaded \(loadedCount) images from disk cache (\(Int(file.age))s old, \(skipped) expired by volatility TTL)"
                    )
                }
            }
        }
        watchDiskLoad(load)
    }

    /// Decodes the entries still within their item's TTL that fill a gap in the live cache; nil when cancelled.
    /// Only a prefilter: the cache can fill during the decode, so the merge still asks diskGapFillSelections.
    nonisolated func decodeGapFill(
        _ file: MenuBarItemImageCacheDiskStore.SaveFileContents,
        classifications: [String: MenuBarItemVolatilityIndex.Volatility],
        occupiedIdentifiers: Set<String>,
        isCancelled: () -> Bool = { false }
    ) -> (images: [MenuBarItemTag: MenuBarItemGlyphCapture], expiredCount: Int)? {
        var expiredCount = 0
        var parsed = [(tag: MenuBarItemTag, entry: [String: Any])]()
        for (tagString, entry) in file.entries {
            let wasConcealed = entry["concealed"] as? Bool ?? false
            let canonicalKey = MenuBarItemTag.canonicalPersistentIdentifier(tagString)
            let volatility: MenuBarItemVolatilityIndex.Volatility? = if classifications[canonicalKey] == .stable {
                .stable
            } else {
                classifications[tagString] ?? classifications[canonicalKey]
            }
            guard file.age <= diskStore.diskCacheTTL(for: volatility, wasConcealed: wasConcealed) else {
                expiredCount += 1
                continue
            }
            guard let tag = Self.diskEntryTag(identifier: tagString, instanceIndex: entry["instance"] as? Int ?? 0) else {
                continue
            }
            parsed.append((tag, entry))
        }

        var claimed = occupiedIdentifiers
        let candidates = parsed
            .sorted { $0.tag.tagIdentifier < $1.tag.tagIdentifier }
            .filter { claimed.insert($0.tag.tagIdentifier).inserted }

        var images = [MenuBarItemTag: MenuBarItemGlyphCapture]()
        for (tag, entry) in candidates {
            guard !isCancelled() else { return nil }
            if let capture = diskStore.decodeEntry(entry, legacyJSON: file.isLegacyJSON) {
                images[tag] = capture
            }
        }
        return (images, expiredCount)
    }

    /// Holds saves until the load is done, then runs the one that came in meanwhile.
    /// A load replaced or abandoned by then releases nothing.
    @MainActor
    private func watchDiskLoad(_ load: Task<Void, Never>) {
        diskLoadTask = load
        diskLoad.began()
        Task { [weak self] in
            await load.value
            self?.finishDiskLoad(load)
        }
    }

    /// Runs the save a finished load held, unless a newer load or a reset took its place. Only the first call does anything.
    @MainActor
    private func finishDiskLoad(_ load: Task<Void, Never>) {
        guard diskLoadTask == load, diskLoad.finished() else { return }
        saveToDisk()
    }

    /// Applies a decoded disk snapshot without replacing a live capture.
    /// The loader checks its generation before calling this on the main actor.
    @MainActor
    @discardableResult
    func mergeDiskCaptures(_ loaded: [MenuBarItemTag: MenuBarItemGlyphCapture]) -> Int {
        let gapFill = Self.diskGapFillSelections(
            loaded: loaded,
            cachedTags: capturesByTag.keys
        )
        for (tag, image) in gapFill {
            setCapture(image, for: tag)
            // Concealed glyphs may never be read or recaptured this session.
            // Register them now rather than relying on a consumer to do it.
            updateAccessOrder(for: tag)
        }
        return gapFill.count
    }

    /// Abandons any disk load still in flight and makes its merge a no-op.
    ///
    /// Called by every path that empties the cache deliberately. Cancelling
    /// alone is not enough: the task may already be past its last cancellation
    /// check and on its way to the merge, so the generation is what actually
    /// refuses the result.
    @MainActor
    func invalidateDiskLoad() {
        diskLoadTask?.cancel()
        diskLoadTask = nil
        diskLoad.abandoned()
    }
}
