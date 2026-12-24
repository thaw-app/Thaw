//
//  MenuBarItemManager+OverflowPasses.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import MenuBarModel
import ThawAXProvider

@MainActor
protocol OverflowPassPart: AnyObject {
    init()

    /// Only for a hold the user still has out: without it passes would run while they arrange.
    var survivesReset: Bool { get }

    func cancelTasks()
}

extension OverflowPassPart {
    var survivesReset: Bool {
        false
    }

    func cancelTasks() {}
}

/// Held per manager, so tests share nothing.
@MainActor
final class OverflowPassState {
    private var parts = [ObjectIdentifier: any OverflowPassPart]()

    func part<Part: OverflowPassPart>(_: Part.Type = Part.self) -> Part {
        if let existing = parts[ObjectIdentifier(Part.self)] as? Part {
            return existing
        }
        let made = Part()
        parts[ObjectIdentifier(Part.self)] = made
        return made
    }

    func reset() {
        for part in parts.values where !part.survivesReset {
            part.cancelTasks()
        }
        parts = parts.filter(\.value.survivesReset)
    }
}

extension MenuBarItemManager {
    func resetOverflowState() {
        overflowDeficits = OverflowDeficits()
        overflowPassState.reset()
        OverflowSlotReference.reset()
    }
}

extension MenuBarItemManager {
    /// Coalesce environment and cache rebalances to prevent assertion-reflow feedback.
    /// Run the merged request so later observations cannot weaken explicit or immediate intent.
    func scheduleOverflowRebalance(
        cause: RepairOrchestrator.Cause,
        reason: LayoutChangeReason,
        immediate: Bool = false,
        insists: Bool = false
    ) {
        let request = OverflowRebalanceRequest(reason: reason, immediate: immediate, insists: insists)
        let merged = request.merged(into: overflowRebalance.intent)
        overflowRebalance.request(merged, cause: cause, on: repairs)
        let readCache: @MainActor () async -> Void = { [weak self] in await self?.cacheItemsRegardless(skipRecentMoveCheck: true) }
        overflowRebalance.arm { turn in
            Task { [weak self] in
                guard let self else { return }
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled, let hold = await self.repairs.enter(.overflowRebalance) else { return }
                // Read after the wait, so requests merged while queued are honoured.
                let effective = self.overflowRebalance.intent ?? request
                let aftermath = RepairTurn.Aftermath()
                let didRebalance = await self.rebalanceOverflowIfNeeded(
                    reason: effective.reason,
                    immediate: effective.immediate,
                    insists: effective.insists,
                    aftermath: aftermath,
                    permit: StoreWritePermit(hold)
                )
                self.repairs.leave(hold)
                await aftermath.readCacheIfOwed(readCache)
                // Cancelled tasks leave merged intent for their replacements.
                guard !Task.isCancelled else { return }
                self.overflowRebalance.fulfil(turn)
                await self.runOverflowRebalanceFollowUp(didRebalance: didRebalance)
            }
        }
    }
}

extension MenuBarItemManager {
    /// A recent full read outranks the engine's view.
    func isNativeOverflowStillUp(_ controller: any MenuBarSectionControlling, on display: CGDirectDisplayID) -> Bool {
        controller.isNativeOverflowActive(on: display)
            && !MenuBarItemAXProvider.nativeOverflowRecentlyAbsent(on: display, within: Self.overflowArrowReadFreshness)
    }

    static let overflowArrowReadFreshness: Duration = .seconds(2)

    /// The engine trails the bar by up to 15 seconds both ways, so under Native hiding the bar itself is read.
    func nativeOverflowUpOnBar(_ controller: any MenuBarSectionControlling, on display: CGDirectDisplayID) async -> Bool {
        guard host.isNativeHidingActive() else { return isNativeOverflowStillUp(controller, on: display) }
        let observed = await MenuBarItemAXProvider.nativeOverflowObservationConcurrent(on: display)
        return Self.overflowArrowUp(observed: observed) { isNativeOverflowStillUp(controller, on: display) }
    }

    /// The engine decides only when the bar could not be read.
    nonisolated static func overflowArrowUp(observed: NativeOverflowObservation, engine: () -> Bool) -> Bool {
        switch observed {
        case .present: true
        case .absent: false
        default: engine()
        }
    }
}
