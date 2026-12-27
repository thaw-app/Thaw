//
//  MenuBarItemManager+OverflowPacing.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawAXProvider

/// Passes run on a cache publication or when the arrow changes, so an arrow that stays up asks for nothing.
nonisolated struct OverflowPassPacing {
    private(set) var isFollowUpSpent = false
    private(set) var isDeferralPending = false

    /// One follow-up per arrow, until a pass changes something, so this cannot loop.
    mutating func needsFollowUp(nativeOverflowActive: Bool, changed: Bool) -> Bool {
        guard nativeOverflowActive else {
            isFollowUpSpent = false
            return false
        }
        // Checked once more after a fresh read: the engine reports the arrow gone late.
        if changed {
            isFollowUpSpent = false
            return true
        }
        guard !isFollowUpSpent else { return false }
        isFollowUpSpent = true
        return true
    }

    /// One waits at a time.
    mutating func beginDeferral() -> Bool {
        guard !isDeferralPending else { return false }
        isDeferralPending = true
        return true
    }

    mutating func endDeferral() {
        isDeferralPending = false
    }
}

@MainActor
final class OverflowPassScheduler: OverflowPassPart {
    var pacing = OverflowPassPacing()
    var followUp: Task<Void, Never>?
    var deferred: Task<Void, Never>?
    /// What the pass that waits was asked to do.
    var waiting: OverflowRebalanceRequest?

    func cancelTasks() {
        followUp?.cancel()
        deferred?.cancel()
    }
}

extension MenuBarItemManager {
    private var overflowPassScheduler: OverflowPassScheduler {
        overflowPassState.part()
    }

    static let overflowFollowUpDelay: Duration = .seconds(1)

    /// Returns `changed`.
    func followingUpOverflowPass(changed: Bool, nativeOverflowActive: Bool) -> Bool {
        let scheduler = overflowPassScheduler
        guard host.isNativeHidingActive(), scheduler.pacing.needsFollowUp(nativeOverflowActive: nativeOverflowActive, changed: changed) else {
            return changed
        }
        scheduler.followUp?.cancel()
        scheduler.followUp = Task { [weak self] in
            try? await Task.sleep(for: Self.overflowFollowUpDelay)
            guard !Task.isCancelled else { return }
            if let display = NSScreen.activeMenuBarScreenOrMain?.displayID {
                // Off the main thread, so the pass sees whether the arrow stayed.
                _ = await MenuBarItemAXProvider.nativeOverflowObservationConcurrent(on: display)
            }
            guard !Task.isCancelled else { return }
            self?.scheduleOverflowRebalance(cause: .nativeOverflowChanged, reason: .externalChange, immediate: true)
        }
        return changed
    }

    /// Always false: this pass changed nothing.
    func deferOverflowPass(by remaining: Duration, reason: LayoutChangeReason, immediate: Bool = false, insists: Bool = false) -> Bool {
        let scheduler = overflowPassScheduler
        guard host.isNativeHidingActive() else { return false }
        scheduler.waiting = OverflowRebalanceRequest(reason: reason, immediate: immediate, insists: insists).merged(into: scheduler.waiting)
        guard scheduler.pacing.beginDeferral() else { return false }
        scheduler.deferred = Task { [weak self] in
            try? await Task.sleep(for: max(remaining, .zero))
            scheduler.pacing.endDeferral()
            let request = scheduler.waiting
            scheduler.waiting = nil
            guard !Task.isCancelled, let request else { return }
            self?.scheduleOverflowRebalance(cause: .cachePublished, reason: request.reason, immediate: request.immediate, insists: request.insists)
        }
        return false
    }

    /// How long an observing pass waits for a ⌘-drag and its quiet period. Nil runs it now.
    nonisolated static func arrangingWait(nativeHiding: Bool, observing: Bool, isDragging: Bool, sinceDragEnd: Duration?, quiet: Duration) -> Duration? {
        guard nativeHiding, observing else { return nil }
        if isDragging { return quiet }
        guard let sinceDragEnd, sinceDragEnd < quiet else { return nil }
        return quiet - sinceDragEnd
    }

    /// The cache is not read during a drag, so a pass would conceal or return items under the pointer from an old one.
    func overflowWaitsForArranging(_ reason: LayoutChangeReason, immediate: Bool = false, insists: Bool = false) -> Bool {
        guard let wait = Self.arrangingWait(
            nativeHiding: host.isNativeHidingActive(),
            observing: !reason.permitsOrderEnforcement,
            isDragging: host.isUserDraggingItem(),
            sinceDragEnd: lastUserMenuBarDragEnd.map { $0.duration(to: .now) },
            quiet: Self.userArrangementQuietPeriod
        ) else { return false }
        _ = deferOverflowPass(by: wait, reason: reason, immediate: immediate, insists: insists)
        return true
    }
}

/// An arrow that stays up asks for no pass, and a single request can be lost.
nonisolated struct OverflowArrowPatience {
    enum Step: Equatable {
        case wait
        case ask
        /// Like ask, but not put off by an incomplete read.
        case insist
    }

    /// Longer than an ordinary pass and its slide take.
    static let grace: Duration = .seconds(8)
    static let interval: Duration = .seconds(6)
    /// Some bars are too full for any plan, so the asking slows down.
    static let slowInterval: Duration = .seconds(60)
    static let promptAsks = 6
    static let ordinaryAsks = 1

    private var upSince: ContinuousClock.Instant?
    private var lastAsk: ContinuousClock.Instant?
    private var asks = 0

    /// `isBusy` is for times when the arrow may be up for a moment, as with a hidden item open.
    mutating func step(isUp: Bool, isBusy: Bool, at now: ContinuousClock.Instant) -> Step {
        guard isUp, !isBusy else {
            self = Self()
            return .wait
        }
        let since = upSince ?? now
        upSince = since
        guard since.duration(to: now) >= Self.grace else { return .wait }
        if let lastAsk, lastAsk.duration(to: now) < (asks < Self.promptAsks ? Self.interval : Self.slowInterval) { return .wait }
        lastAsk = now
        asks += 1
        return asks <= Self.ordinaryAsks ? .ask : .insist
    }
}

@MainActor
final class OverflowArrowWatch: OverflowPassPart {
    var task: Task<Void, Never>?

    /// Overflow turned off and on again starts no new watch.
    var survivesReset: Bool {
        true
    }
}

extension MenuBarItemManager {
    private static let arrowWatchInterval: Duration = .seconds(3)

    /// Once per launch. A look takes milliseconds.
    func startOverflowArrowWatch() {
        let watch: OverflowArrowWatch = overflowPassState.part()
        guard watch.task == nil else { return }
        watch.task = Task { [weak self] in
            var patience = OverflowArrowPatience()
            var roomReads = OverflowRoomReads()
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.arrowWatchInterval)
                guard let self else { return }
                let isUp = await isOverflowArrowUp()
                if isUp { roomReads.pause() }
                let isMenuOpen = isUp ? await menuOpenMonitor.isAnyMenuOpen() : false
                switch patience.step(isUp: isUp, isBusy: isMenuOpen || isBarChangingForUser, at: .now) {
                case .wait:
                    if !isUp { await readBarForFreedRoom(&roomReads) }
                case .ask: await askForOverflow(insists: false)
                case .insist:
                    guard !isBarChangingForUser else { continue }
                    hideLeftovers()
                    await askForOverflow(insists: true)
                }
            }
        }
    }

    private func isOverflowArrowUp() async -> Bool {
        guard host.isNativeHidingActive(), configuration.enableMenuBarItemOverflow == true, let display = Bridging.getActiveMenuBarDisplayID() else { return false }
        if case .present = await MenuBarItemAXProvider.nativeOverflowObservationConcurrent(on: display) { return true }
        return false
    }

    /// A section the display's setting always shows is no reason to leave the arrow up.
    private var isSectionShownByUser: Bool {
        sectionController?.revealedSection != nil && appState?.menuBarManager.alwaysShowHiddenItemsController?.isEnabled != true
    }

    /// Arranging, a revealed section, or an item in use from the Thaw Bar.
    private var isBarChangingForUser: Bool {
        barSettling.isSettling || isUserArrangingMenuBar || overflowArrangingHold.isHeld || isSectionShownByUser
            || coveredBar?.cover != nil || !overflowRevealRoom.added.isEmpty
    }

    /// No plan can count it, so no plan makes room for it.
    private func hideLeftovers() {
        guard let controller = sectionController, controller.revealedSection == nil else { return }
        for item in managedItems where !item.isControlItem && !item.tag.isSystemItem && !controller.isEffectivelyConcealed(item) {
            let isAway = controller.authoredSection(for: item.uniqueIdentifier) != .visible
                || ItemConcealment.isConcealed(item.uniqueIdentifier, in: controller.overflowHiddenIdentifiers)
            if isAway { controller.concealTemporarilyRevealedItemUnlessHeld(item.uniqueIdentifier) }
        }
    }

    /// `insists` only skips the wait for a complete read, which a folded bar may never give.
    private func askForOverflow(insists: Bool) async {
        MenuBarItemManager.diagLog.warning("overflow: macOS's arrow stayed up; reading the bar and making room again (\(insists ? "insisting" : "asking"))")
        await cacheItemsRegardless(skipRecentMoveCheck: true, resolveSourcePID: true)
        guard !isBarChangingForUser else { return }
        scheduleOverflowRebalance(cause: .nativeOverflowChanged, reason: .externalChange, immediate: true, insists: insists)
    }
}

/// Room can free up with no change in the window list, as when a Live Activity ends, so while overflow
/// conceals items the bar itself is read now and then.
nonisolated struct OverflowRoomReads {
    static let interval: Duration = .seconds(8)

    private var lastRead: ContinuousClock.Instant?
    /// Cached pills the last read did not find.
    private var missing = Set<String>()

    /// A miss from before a pause in the reads doesn't count toward two in a row.
    mutating func pause() {
        missing = []
    }

    /// A missing pill is looked for again at once.
    mutating func isDue(isConcealing: Bool, at now: ContinuousClock.Instant) -> Bool {
        guard isConcealing else {
            self = Self()
            return false
        }
        if let lastRead {
            if lastRead.duration(to: now) >= Self.interval {
                pause()
            } else if missing.isEmpty {
                return false
            }
        }
        lastRead = now
        return true
    }

    /// Two reads in a row have to miss the same pill, since pills flicker as the bar reflows.
    /// Nil onBar is a read that missed part of the bar, so the count starts over.
    mutating func hasPillLeft(cached: Set<String>, onBar: Set<String>?) -> Bool {
        guard let onBar else {
            missing = []
            return false
        }
        let gone = cached.subtracting(onBar)
        let isConfirmed = !gone.isDisjoint(with: missing)
        missing = isConfirmed ? [] : gone
        return isConfirmed
    }

    static func pills(in items: [MenuBarItem]) -> Set<String> {
        Set(items.filter(\.tag.isTransientIndicator).map { OverflowPillReservations.baseIdentifier($0.uniqueIdentifier) })
    }
}

extension MenuBarItemManager {
    /// Publishing the read runs the overflow pass, which brings back what fits.
    func readBarForFreedRoom(
        _ reads: inout OverflowRoomReads,
        read: () async -> [MenuBarItem] = { await MenuBarItem.getMenuBarItems(resolveSourcePID: false) },
        publish: (MenuBarItemManager) async -> Void = { await $0.cacheItemsRegardless(skipRecentMoveCheck: true) }
    ) async {
        let isConcealing = host.isNativeHidingActive() && configuration.enableMenuBarItemOverflow == true
            && sectionController?.overflowHiddenIdentifiers.isEmpty == false
        guard !isBarChangingForUser else { return reads.pause() }
        guard reads.isDue(isConcealing: isConcealing, at: .now) else { return }
        // Makes the next cache tick compare the other items.
        periodicWindowListSignature = nil
        let items = await read()
        let pills = Self.isWholeBar(items, cached: itemCache.managedItems) ? OverflowRoomReads.pills(in: items) : nil
        guard reads.hasPillLeft(cached: OverflowRoomReads.pills(in: itemCache.managedItems), onBar: pills) else { return }
        MenuBarItemManager.diagLog.debug("overflow: a pill left the bar; reading it again for the items it kept away")
        await publish(self)
    }
}
