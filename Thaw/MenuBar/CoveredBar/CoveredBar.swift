//
//  CoveredBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawCapture
import ThawConcurrency

/// macOS draws a hidden app nowhere, so the bar is covered with a still of itself while the app is shown and photographed.
/// putBack() is the one way the reveal and its room end, unless a click takes them over.
@MainActor
final class CoveredBar {
    unowned let appState: AppState
    var cover: CoverSession?
    var task: Task<Void, Never>?
    /// All of one app.
    var revealed: [MenuBarItem] = []
    /// Nil while it is closed.
    private(set) var contents: Contents?
    /// Set when the Thaw Bar closes.
    private(set) var closedFolder: [String]?
    /// On the clock events are stamped with.
    var closedAt: TimeInterval = 0
    var readers = BarReaders()
    /// Kept until the bar is read again: its items are where it showed them.
    var uncovered: CoverSession?
    var rereading: Task<Void, Never>?
    /// A second click must not forget what the first showed, or nothing hides it again.
    var shownForClicks: [String: Int] = [:]
    let diagLog = DiagLog(category: "CoveredBar")

    /// `folder` hangs from the section, or opened on its own when there is none.
    nonisolated struct Contents: Equatable {
        var section: MenuBarSection.Name?
        var folder: [String]?
    }

    /// How long after the Thaw Bar closed a click on one of its items can still arrive.
    private static let clickGrace: Duration = .milliseconds(250)
    private static let failureLimit = 12
    private static let turnLength = 3
    static let clickLimit: Duration = .milliseconds(2500)
    static let ownerLimit: Duration = .milliseconds(300)
    static let pressLimit: Duration = .milliseconds(1500)
    private static let appearLimit: Duration = .milliseconds(1500)
    /// Longer than any capture of a pass may take by its own limits.
    private static let passLimit: Duration = .seconds(15)
    /// How many of the tries wait for an app on its way out.
    private static let goingTries = 5

    init(appState: AppState) {
        self.appState = appState
    }

    isolated deinit {
        task?.cancel()
    }

    /// The item cache has its place beneath the cover until it is read again.
    var anchorIcon: ThawBarAnchorIcon? {
        (cover ?? uncovered)?.anchorIcon
    }

    var manager: MenuBarItemManager {
        appState.itemManager
    }

    var controller: any MenuBarSectionControlling {
        appState.menuBarManager.sectionController
    }

    // MARK: The Thaw Bar

    /// Nil when the bar isn't covered.
    func listed(in section: MenuBarSection.Name) -> [MenuBarItem]? {
        cover?.listed[section]
    }

    func didReorder(_ section: MenuBarSection.Name, to order: [MenuBarItem]) {
        cover?.listed[section] = order
    }

    /// A cover that is up stays; only the apps beneath it change.
    func thawBarDidShow(_ contents: Contents) {
        guard self.contents != contents else { return }
        self.contents = contents
        replaceTask { await $0.present(contents) }
    }

    func thawBarDidClose() {
        guard let contents else { return }
        closedFolder = contents.section == nil ? contents.folder : nil
        self.contents = nil
        closedAt = ProcessInfo.processInfo.systemUptime
        replaceTask { covered in
            try? await Task.sleep(for: Self.clickGrace)
            guard !Task.isCancelled else { return }
            await covered.putBack()
        }
    }

    /// No step of the task before lands in the middle of `body`.
    func replaceTask(_ body: @escaping @MainActor (CoveredBar) async -> Void) {
        let previous = task
        previous?.cancel()
        task = Task { [weak self, weak appState] in
            await previous?.value
            // appState is held for as long as body runs, since it is where everything here comes from.
            guard let self, let appState, !Task.isCancelled else { return }
            await body(self)
            withExtendedLifetime(appState) {}
        }
    }

    // MARK: Showing

    /// Displays that came or went end it. A bar that hides takes its cover along and does not.
    func canCover(_ cover: CoverSession) -> Bool {
        cover.hasSameDisplays && !cover.isOutgrown && mayStay(cover)
    }

    func mayStay(_ cover: CoverSession) -> Bool {
        manager.host.isNativeHidingActive() && cover.stands && !readers.areInUse()
    }

    func present(_ contents: Contents) async {
        // An item clicked a moment ago has the real bar; start over from what it looks like now.
        if !leavesBarToShownItem(), cover?.isHandedOver == true { uncover() }
        guard manager.host.isNativeHidingActive(), ScreenCapture.hasCachedScreenRecordingPermission, !readers.areInUse(),
              !appState.settings.alwaysUseAppIconForMenuBarItems, ConcealedPrewarmGate.mayReveal(for: appState)
        else { return await putBack() }
        // The Thaw Bar opens first; nothing here may hold it up.
        try? await Task.sleep(for: .milliseconds(150))
        var tries = 0
        while !Task.isCancelled {
            // Nothing is tried while nobody can see the bar, and the tries start over afterward.
            guard isWatched else {
                tries = 0
                try? await Task.sleep(for: .seconds(1))
                continue
            }
            switch await showPictures(of: contents, tries: tries) {
            case .finished: return
            case .barWanted: await waitForDragToEnd()
            case .notTried: try? await Task.sleep(for: .milliseconds(500))
            case .unsettled:
                tries += 1
                try? await Task.sleep(for: PicturePace.retryDelay(afterTries: tries))
            }
        }
    }

    private enum Outcome {
        case finished
        case barWanted
        /// Something else has to end first, which says nothing about the bar.
        case notTried
        /// Tried again for as long as the Thaw Bar is open.
        case unsettled
    }

    private func showPictures(of contents: Contents, tries: Int) async -> Outcome {
        // An item opened a moment ago can still be on the bar, and those that made room for it still away.
        await waitForWholeBar(every: .milliseconds(250))
        // Before the slot below, which throws away a read that is under way.
        if cover == nil { await rereading?.value }
        // VoiceOver can have started while the bar was waited for.
        guard !Task.isCancelled, cover != nil || !readers.areInUse() else { return .finished }
        let listed = cover?.listed ?? currentLists()
        let folder = contents.folder.map { folderItems($0, listed: listed) } ?? []
        let section = contents.section.flatMap { listed[$0] } ?? []
        let apps = targets(among: CoveredBarTargets.items(ofFolder: folder.filter { !isShownAnyway($0) }, thenOf: section))
        guard !apps.isEmpty else {
            await putBack()
            return .finished
        }
        if let outcome = await hindrance() { return outcome }
        // Free, as hindrance() saw a moment ago, so this does not wait.
        let slot = appState.imageCache.prewarmSlot
        await slot.begin()
        defer { slot.end() }
        await coverBar(listed: listed, tries: tries)
        guard let cover else { return .unsettled }
        // The displays or the front app's menus changed. The next try covers the bars as they are now.
        guard cover.hasSameDisplays, !cover.isOutgrown else {
            await putBack()
            return .unsettled
        }
        if let members = contents.folder { cover.folders[members] = folder }
        await photograph(apps, beneath: cover)
        // Closing the Thaw Bar cancels this and puts the bar back itself.
        guard !Task.isCancelled else { return .finished }
        await putBack()
        let wasCutShort = cover.isOutgrown || !cover.hasSameDisplays || !isWatched
        let refreshes = appState.imageCache.configuration.iconRefreshInterval > 0
        let again = PicturePace.startAgain(refreshes: refreshes, wasCutShort: wasCutShort, isNativeHiding: manager.host.isNativeHidingActive())
        return cover.isBarWanted ? .barWanted : again ? .unsettled : .finished
    }

    /// Nil when the bar can be covered and photographed now.
    private func hindrance() async -> Outcome? {
        // A menu that is open now would be on the still for as long as the cover is up. Asked before the slot is taken, which ends other captures.
        let isMenuOpen = await cover == nil ? manager.menuOpenMonitor.isAnyMenuOpen(fresh: true) : false
        guard !Task.isCancelled else { return .finished }
        // Waiting in line for the slot could not be cancelled.
        return isMenuOpen || appState.imageCache.prewarmSlot.isHeld ? .notTried : nil
    }

    private func coverBar(listed: [MenuBarSection.Name: [MenuBarItem]], tries: Int) async {
        guard cover == nil else { return }
        // One that macOS goes on drawing all the same must not keep the pictures from ever starting.
        let going = tries < Self.goingTries ? hiddenApps() : []
        let isGoing = { (pid: pid_t) in NSRunningApplication(processIdentifier: pid)?.itemOwnerName.map(going.contains) ?? false }
        cover = await CoverSession.make(leadDisplay: Bridging.activeMenuBarDisplayID, items: manager.managedItems, listed: listed, isGoing: isGoing) { [weak self] cover, x, event in
            self?.press(on: cover, atX: x, with: event)
        }
        diagLog.debug(cover.map { "covered \($0.summary)" } ?? "not covering the bar yet: it is changing")
        // The still has to be on screen before anything moves beneath it.
        try? await Task.sleep(for: .milliseconds(50))
    }

    private func waitForDragToEnd() async {
        var free = 0
        while free < 3, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
            free = NSEvent.modifierFlags.contains(.command) || MouseHelpers.isButtonPressed() ? 0 : free + 1
        }
    }

    /// Ends early once the user reaches for the bar or VoiceOver starts.
    private func pause(_ duration: Duration, beneath cover: CoverSession) async {
        let end = SuspendingClock.now + duration
        while end > .now, !Task.isCancelled, !cover.isBarWanted, canCover(cover) { try? await Task.sleep(for: .milliseconds(40)) }
    }

    private func currentLists() -> [MenuBarSection.Name: [MenuBarItem]] {
        Dictionary(uniqueKeysWithValues: MenuBarSection.Name.allCases.map { section in
            (section, ThawBarItems.items(in: section, itemManager: manager, menuBarManager: appState.menuBarManager))
        })
    }

    private func targets(among listed: [MenuBarItem]) -> [[MenuBarItem]] {
        let items = listed.filter { !$0.isControlItem && !$0.tag.isSystemItem }
        let kinds = appState.imageCache.volatilityIndex.classificationsByKey()
        let candidates: [CoveredBarTargets.Item] = items.map { item in
            let kind = kinds[item.tag.tagIdentifier] ?? .unknown
            return CoveredBarTargets.Item(identifier: item.uniqueIdentifier, app: item.tag.namespace.description, changes: kind == .live || kind == .occasional)
        }
        return CoveredBarTargets.apps(among: candidates).map { app in items.filter { $0.tag.namespace.description == app } }
    }

    private func photograph(_ apps: [[MenuBarItem]], beneath cover: CoverSession) async {
        var left = apps
        var taken = 0
        var quiet = PicturePace.Quiet(apps: apps.map(Self.name(of:)))
        // With refreshing turned off, one picture per opening is all.
        let refreshes = appState.imageCache.configuration.iconRefreshInterval > 0
        while !left.isEmpty, !Task.isCancelled, !cover.isBarWanted, canCover(cover), isWatched {
            let app = left.removeFirst()
            await reveal(app)
            // Drawn is not yet in place: other items still slide across, and would be on the picture.
            let owners = Set(app.flatMap(\.reactionPIDs))
            let isValid = { !cover.isBarWanted && self.canCover(cover) }
            _ = await cover.waitForClicked(owners, othersReturn: false, for: Self.appearLimit, while: isValid)
            await cover.waitForSlide(of: owners, while: isValid)
            let turn: Int? = left.isEmpty ? nil : Self.turnLength
            let pictures = await photograph(app, beneath: cover, limit: refreshes ? turn : 1, quiet: &quiet)
            taken += pictures
            if pictures > 0, refreshes { left.append(app) } else { quiet.drop(Self.name(of: app)) }
        }
        diagLog.debug("took \(taken) live picture(s) of \(apps.count) app(s)")
        if taken > 0 { appState.imageCache.saveToDisk() }
    }

    private nonisolated static func name(of app: [MenuBarItem]) -> String {
        app.first?.tag.namespace.description ?? ""
    }

    /// Each step stops when the Thaw Bar has closed.
    private func reveal(_ app: [MenuBarItem]) async {
        guard let lead = app.first, revealed.first?.tag.namespace != lead.tag.namespace else { return }
        concealRevealed()
        manager.overflowRevealRoom.isOwnedByCover = true
        await manager.makeRoomForReveal(of: lead, controller: controller)
        guard !Task.isCancelled else { return }
        revealed = app
        cover?.shownApps.insert(lead.tag.namespace.description)
        await manager.seatAndRevealTemporarily(lead, controller: controller)
        controller.refresh(forceRestrictionPulse: false, forceReapply: true)
    }

    /// No faster than the user's refresh setting. Returns how many.
    private func photograph(_ app: [MenuBarItem], beneath cover: CoverSession, limit: Int?, quiet: inout PicturePace.Quiet) async -> Int {
        let keys = Set(app.map { MenuBarItemTag.canonicalPersistentIdentifier($0.uniqueIdentifier) })
        var rounds = 0, taken = 0, failures = 0
        while !Task.isCancelled, !cover.isBarWanted, canCover(cover), isWatched, failures < Self.failureLimit, rounds < limit ?? .max {
            let pass = Task { [appState, known = cover.known] in
                await appState.imageCache.photographDrawnTargets(keys, appState: appState, replacing: true, known: known)
            }
            // Left behind when this is cancelled, so closing the Thaw Bar never waits for a capture.
            guard let result = try? await withAbandoningTimeout(Self.passLimit, operation: { await pass.value }) else {
                pass.cancel()
                quiet.note(Self.name(of: app), isUnchanged: false)
                break
            }
            // A picture that did not change is not published, so it counts as drawn all the same.
            if result.wasDrawn { rounds += 1; failures = 0 } else { failures += 1; await showAgain(app, beneath: cover) }
            if taken == 0, result.captured > 0 { diagLog.debug("first live picture: \(result.line)") }
            if !result.wasDrawn, failures == 3 { diagLog.debug("no live picture yet: \(result.line)") }
            taken += result.captured
            quiet.note(Self.name(of: app), isUnchanged: result.wasDrawn && result.captured == 0)
            // Done ahead, so a click later has nothing to wait for.
            if rounds == 1, result.wasDrawn { await manager.prepareRevealRoomReturn() }
            guard !Task.isCancelled, !cover.isBarWanted else { break }
            let interval = max(appState.imageCache.configuration.iconRefreshInterval, 0.5)
            // What the still shows live, such as a clock, keeps its pace.
            for _ in 0 ..< PicturePace.pauses(unchanged: quiet.rounds, pause: interval) where !Task.isCancelled && !cover.isBarWanted && canCover(cover) {
                await cover.refreshLiveSeats()
                await pause(rounds == 0 ? .milliseconds(250) : .seconds(interval), beneath: cover)
            }
        }
        return rounds
    }
}

@MainActor
final class CoveredBarSlot: OverflowPassPart {
    var coveredBar: CoveredBar?

    /// Forgetting it with overflow turned off would leave a cover nobody can take down.
    var survivesReset: Bool {
        true
    }
}

extension MenuBarItemManager {
    /// Nil until the bar first opened.
    var coveredBar: CoveredBar? {
        let slot: CoveredBarSlot = overflowPassState.part()
        return slot.coveredBar
    }

    /// `contents` is nil once the Thaw Bar closed.
    func thawBarPresentationDidChange(_ contents: CoveredBar.Contents?, appState: AppState) {
        let slot: CoveredBarSlot = overflowPassState.part()
        guard let contents else {
            slot.coveredBar?.thawBarDidClose()
            return
        }
        if slot.coveredBar == nil { slot.coveredBar = CoveredBar(appState: appState) }
        slot.coveredBar?.thawBarDidShow(contents)
    }
}
