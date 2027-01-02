//
//  ControlItemRecovery.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit
import ThawAXProvider

/// What the recovery reads from the icon and does to it.
@MainActor
protocol RecoverableItem: AnyObject {
    var identifier: ControlItem.Identifier { get }
    /// Nil while the item has no window.
    var windowFrame: CGRect? { get }
    var isAddedToMenuBar: Bool { get }
    var showsThawIcon: Bool { get }
    var placementBlock: ControlItem.PlacementBlock? { get set }
    var diagLog: DiagLog { get }

    @discardableResult
    func requestMenuBarAgentPositionRefresh() -> Bool
    func removeFromMenuBar()
    func addToMenuBar()
    func redraw()
    @discardableResult
    func republishIfUnseated() -> ControlItem.RepublishDecision
}

extension ControlItem: RecoverableItem {
    var windowFrame: CGRect? {
        window?.frame
    }

    var showsThawIcon: Bool {
        configuration.showThawIcon
    }

    func redraw() {
        updateStatusItem()
    }
}

/// Brings Thaw's icon back when macOS leaves its window off the menu bar, one step per cooldown.
@MainActor
final class ControlItemRecovery {
    /// The time and the system state the steps depend on. Tests pass their own.
    struct Environment {
        var now: @MainActor () -> ContinuousClock.Instant = { .now }
        var sleep: @MainActor (Duration) async -> Void = { try? await Task.sleep(for: $0) }
        var screenFrames: @MainActor () -> [CGRect] = { NSScreen.screens.map(\.frame) }
        /// Nil when the switch in System Settings can't be read.
        var systemAllowsThaw: @MainActor () -> Bool? = MenuBarAllowState.ofThaw
        var overflowArrowFrames: @MainActor () -> [CGRect] = { MenuBarItemAXProvider.nativeOverflowControlFramesCachedOnly(on: nil) }
        var refreshMenuBarFullness: @MainActor () -> Void = ControlItem.refreshMenuBarFullness
    }

    /// The icon owns this, so it outlives it.
    private unowned let item: any RecoverableItem
    private let environment: Environment

    /// Pending re-check for a persistent off-band frame. See noteDegenerateFrame().
    private var offBandRecoveryTask: Task<Void, Never>?
    private var lastOffBandEscalation: ContinuousClock.Instant?
    private var offBandRecoveryLevel = 0
    private var offBandRecoveryCycle = 0
    private var offBandRecoveryExhausted = false

    init(item: any RecoverableItem, environment: Environment = Environment()) {
        self.item = item
        self.environment = environment
    }

    deinit {
        offBandRecoveryTask?.cancel()
    }

    /// Nothing is off-band about an icon the user turned off, so the
    /// ladder starts over with its full budget if it is turned back on.
    func stop() {
        offBandRecoveryTask?.cancel()
        offBandRecoveryTask = nil
        restoreOffBandLadder()
    }

    /// Records why the item is still missing and returns it.
    @discardableResult
    private func notePlacementBlocked() -> ControlItem.PlacementBlock {
        let block = ControlItem.placementBlock(systemAllowsThaw: environment.systemAllowsThaw(), overflowArrowFrames: environment.overflowArrowFrames())
        environment.refreshMenuBarFullness()
        if item.placementBlock != block {
            item.placementBlock = block
            if block == .deniedBySystem {
                item.diagLog.warning(
                    "macOS has \(Constants.displayName) switched off in its menu bar settings; waiting for the switch instead of re-registering"
                )
            }
        }
        return block
    }

    func needsOffBandRecovery(_ frame: CGRect) -> Bool {
        OffBandRecoveryRule.needsRecovery(
            frame,
            isThawIcon: item.identifier == .visible,
            showsIcon: item.showsThawIcon,
            screenFrames: environment.screenFrames()
        )
    }

    /// Called from the geometry stream for every degenerate frame. Rearms a
    /// delayed re-check that escalates one rung per cooldown while the live
    /// frame stays off-band.
    func noteDegenerateFrame() {
        guard item.identifier == .visible else { return }
        guard !offBandRecoveryExhausted, offBandRecoveryTask == nil else { return }
        offBandRecoveryTask = Task { @MainActor [weak self, environment] in
            await environment.sleep(.seconds(2))
            guard let self, !Task.isCancelled else { return }
            self.offBandRecoveryTask = nil
            self.escalateIfStillOffBand()
        }
    }

    private func escalateIfStillOffBand() {
        // A missing window is not health: an item that is added and has none counts as off-band.
        let frame = item.windowFrame ?? (item.isAddedToMenuBar ? CGRect.zero : nil)
        guard let frame, needsOffBandRecovery(frame) else { return }
        let now = environment.now()
        if let last = lastOffBandEscalation, last.duration(to: now) < ControlItem.offBandEscalationCooldown {
            noteDegenerateFrame()
            return
        }
        lastOffBandEscalation = now
        // Asked on every rung, so the first reading is in by the time the ladder is spent.
        environment.refreshMenuBarFullness()

        // Switched off in System Settings: no rung can seat the item, so only the switch is watched.
        if environment.systemAllowsThaw() == false {
            notePlacementBlocked()
            return scheduleRepublishRearmRetry()
        }

        switch ControlItem.offBandRecoveryAction(
            takenInCycle: offBandRecoveryLevel,
            cycle: offBandRecoveryCycle
        ) {
        case .nudge:
            offBandRecoveryLevel += 1
            item.diagLog.warning(
                "visible status item still off-band (\(NSStringFromRect(frame))); nudging MenuBarAgent positions"
            )
            item.requestMenuBarAgentPositionRefresh()
            noteDegenerateFrame()

        case .toggleVisibility:
            offBandRecoveryLevel += 1
            item.diagLog.warning(
                "visible status item still off-band; toggling visibility to force re-placement"
            )
            let wasAdded = item.isAddedToMenuBar
            item.removeFromMenuBar()
            if wasAdded {
                item.addToMenuBar()
            }
            item.redraw()
            noteDegenerateFrame()

        case .republishStatusItem:
            offBandRecoveryCycle += 1
            offBandRecoveryLevel = 0
            item.diagLog.warning("visible status item still off-band; re-publishing the status item")
            _ = item.republishIfUnseated()
            noteDegenerateFrame()

        case .exhausted:
            offBandRecoveryExhausted = true
            notePlacementBlocked()
            item.diagLog.error(
                "off-band recovery exhausted; a re-armed re-register retries in \(ControlItem.republishRearmCooldown)"
            )
            scheduleRepublishRearmRetry()
        }
    }

    /// Keeps one re-armed re-register in flight while the window stays
    /// off-band, at most one per cooldown.
    ///
    /// A frame that reads healthy again clears the exhaustion and stops it.
    private func scheduleRepublishRearmRetry() {
        guard offBandRecoveryTask == nil else { return }
        offBandRecoveryTask = Task { @MainActor [weak self, environment] in
            await environment.sleep(ControlItem.republishRearmCooldown)
            guard let self, !Task.isCancelled else { return }
            self.offBandRecoveryTask = nil
            self.retryRepublishAfterCooldown()
        }
    }

    /// Fires one re-armed re-register, then reschedules while off-band.
    private func retryRepublishAfterCooldown() {
        // A missing window is not health: re-register if the item is added,
        // only keep watching if the user turned it off.
        guard let frame = item.windowFrame else {
            if item.isAddedToMenuBar, notePlacementBlocked() != .deniedBySystem {
                item.republishIfUnseated()
            }
            scheduleRepublishRearmRetry()
            return
        }
        guard needsOffBandRecovery(frame) else {
            // Seated again, or collapsed on purpose; give the ladder its budget back.
            restoreOffBandLadder()
            item.placementBlock = nil
            return
        }
        // A denial outlasts every fresh window, so only the switch is watched.
        guard notePlacementBlocked() != .deniedBySystem else {
            scheduleRepublishRearmRetry()
            return
        }
        switch item.republishIfUnseated() {
        case .republish:
            // A fresh window is out; give the host the escalation cooldown
            // to seat it before judging the frame again.
            lastOffBandEscalation = environment.now()
        case .exhausted:
            break
        }
        scheduleRepublishRearmRetry()
    }

    /// Gives the escalation ladder its full budget again.
    private func restoreOffBandLadder() {
        offBandRecoveryExhausted = false
        offBandRecoveryLevel = 0
        offBandRecoveryCycle = 0
    }

    /// Clears the off-band recovery budget after a display configuration change.
    ///
    /// The budget is spent against one bar geometry; a display arriving or
    /// leaving rebuilds the bar, so the ladder gets a fresh attempt instead of
    /// staying latched off for the session.
    func resetOffBandRecovery() {
        let spentRepublish = ControlItemRepublishBudget.attempts(by: item.identifier) > 0
        guard offBandRecoveryExhausted || offBandRecoveryCycle > 0 || spentRepublish else {
            return
        }
        // Stopping also ends a long wait for the old geometry, which would hold back the fresh attempt.
        stop()
        // The last step was for the old geometry too, so the first new one needn't keep its distance from it.
        lastOffBandEscalation = nil
        item.placementBlock = nil
        ControlItemRepublishBudget.restore(for: item.identifier)
        item.diagLog.notice(
            "off-band recovery budget reset; the display configuration changed"
        )
        noteDegenerateFrame()
    }
}

// MARK: - Rules

extension ControlItem {
    /// What the ladder does next for a persistent off-band window.
    nonisolated enum OffBandRecoveryAction: Equatable {
        /// Nudge the status item's width so MenuBarAgent re-reads the layout.
        case nudge
        /// Withdraw and republish visibility, forcing AppKit to re-place the
        /// window without losing the slot.
        case toggleVisibility
        /// Tear the status item down and register a fresh one.
        case republishStatusItem
        /// This session's recovery budget is spent.
        case exhausted
    }

    /// The rung the ladder takes next. Pure, so the ordering is testable.
    static nonisolated func offBandRecoveryAction(
        takenInCycle: Int,
        cycle: Int,
        maxCycles: Int = maximumRepublishes
    ) -> OffBandRecoveryAction {
        guard cycle < maxCycles else { return .exhausted }
        switch takenInCycle {
        case 0: return .nudge
        case 1: return .toggleVisibility
        default: return .republishStatusItem
        }
    }

    /// How long a rung has to prove itself before the next one fires.
    static nonisolated let offBandEscalationCooldown: Duration = .seconds(5)
}
