//
//  RevealMotion.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Foundation
import MenuBarModel
import ThawConcurrency

/// The thaw-in: a frosted veil over the items a section shows, clearing from the divider outward as they
/// appear, and the same, quicker and toward the divider, as they go.
///
/// macOS draws the items, so the veil is all Thaw draws: a click-through band over the bar that never holds
/// up a reveal or changes what shows. It lasts until its motion ends. Toggling again carries on from where
/// the veil is in the other direction, and an end signal, such as a display, Space or presentation change,
/// takes it down at once.
@MainActor
final class RevealMotion {
    /// What the motion reads and draws with, so tests can run it without a menu bar.
    struct Environment {
        /// True only with the hidden flag on and Reduce Motion off.
        var isAllowed: @MainActor () -> Bool
        /// Where the items a change shows or hides would sit, or nil when Thaw doesn't know.
        var layout: @MainActor (RevealMotionPlan.Change) -> RevealMotionPlan.Layout?
        /// Shows the veil, or replaces the one showing, for a motion that started at the date.
        var present: @MainActor (RevealMotionPlan.Layout, RevealMotionPlan.Motion, Date) -> Void
        var dismiss: @MainActor () -> Void
        var now: @MainActor () -> Date
        var sleep: @MainActor (Duration) async throws -> Void
    }

    private struct Running {
        let layout: RevealMotionPlan.Layout
        let motion: RevealMotionPlan.Motion
        let start: Date
    }

    private let diagLog = DiagLog(category: "RevealMotion")
    private let environment: Environment
    private var running: Running?
    private let ending = TaskSlot()
    private var endSignals: AnyCancellable?

    init(environment: Environment, endSignals: AnyPublisher<Void, Never>) {
        self.environment = environment
        self.endSignals = endSignals.sink { [weak self] in self?.end() }
    }

    /// Plays the motion for a change of the revealed section. Call it after asking for the change.
    func follow(from before: MenuBarSectionName?, to after: MenuBarSectionName?) {
        guard let change = RevealMotionPlan.change(from: before, to: after) else { return }
        guard environment.isAllowed() else {
            diagLog.debug("reveal motion: off (hidden flag or Reduce Motion)")
            end()
            return
        }
        guard let layout = environment.layout(change) else {
            end()
            return
        }
        let now = environment.now()
        let carried = running.map { running in
            RevealMotionPlan.carriedLevels(
                running.motion.levels(at: now.timeIntervalSince(running.start)),
                from: running.layout.slots,
                to: layout.slots
            )
        }
        let motion = RevealMotionPlan.motion(change.direction, slots: layout.slots, startLevels: carried ?? [])
        running = Running(layout: layout, motion: motion, start: now)
        environment.present(layout, motion, now)
        ending.replace { [weak self, sleep = environment.sleep] ticket in
            try? await sleep(.seconds(motion.duration))
            guard let self, ending.isCurrent(ticket) else { return }
            end()
        }
    }

    /// Takes the veil down now.
    func end() {
        ending.cancel()
        guard running != nil else { return }
        running = nil
        environment.dismiss()
    }
}

extension MenuBarManager {
    /// Runs a change to which section is revealed, then lets the reveal motion follow it.
    func followingReveal(_ change: () -> Void) {
        let before = sectionController.revealedSection
        nativeAppHidingExperiment.hidingOrder.follow(change)
        revealMotion?.follow(from: before, to: sectionController.revealedSection)
    }
}
