//
//  PunktoLifecycleTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import PunktoApp
import Testing

/// What the app delegate does when Thaw starts or quits, when the panel saves an order and when
/// Punkto quits.
@MainActor
struct PunktoLifecycleTests {
    @Test(arguments: [
        (hasEngine: false, status: PunktoModel.Status.thawIsRunning, engineStarted: false, expected: PunktoLifecycle.ThawChange.nothing),
        (hasEngine: false, status: .ready, engineStarted: false, expected: .nothing),
        (hasEngine: true, status: .thawIsRunning, engineStarted: true, expected: .relaunchWithoutEngine),
        (hasEngine: true, status: .thawIsRunning, engineStarted: false, expected: .startEngineIfReady),
        (hasEngine: true, status: .ready, engineStarted: true, expected: .startEngineIfReady),
        (hasEngine: true, status: .ready, engineStarted: false, expected: .startEngineIfReady),
        (hasEngine: true, status: .needsAppListAccess, engineStarted: true, expected: .startEngineIfReady),
    ])
    func `Thaw starting relaunches Punkto only when the engine already runs, and otherwise the engine starts if it may`(
        state: (hasEngine: Bool, status: PunktoModel.Status, engineStarted: Bool, expected: PunktoLifecycle.ThawChange)
    ) {
        #expect(PunktoLifecycle.thawChange(hasEngine: state.hasEngine, status: state.status, engineStarted: state.engineStarted) == state.expected)
    }

    @Test
    func `without a model Thaw's change only starts an engine that exists`() {
        #expect(PunktoLifecycle.thawChange(hasEngine: true, status: nil, engineStarted: true) == .startEngineIfReady)
        #expect(PunktoLifecycle.thawChange(hasEngine: false, status: nil, engineStarted: false) == .nothing)
    }

    @Test(arguments: [
        (status: PunktoModel.Status.ready, hasOrderKeeper: true, hasEngine: true, expected: PunktoLifecycle.PanelOrder.engine),
        (status: .ready, hasOrderKeeper: true, hasEngine: false, expected: .orderKeeper),
        (status: .ready, hasOrderKeeper: false, hasEngine: true, expected: .ignore),
        (status: .thawIsRunning, hasOrderKeeper: true, hasEngine: true, expected: .ignore),
        (status: .thawIsRunning, hasOrderKeeper: true, hasEngine: false, expected: .ignore),
        (status: .needsAppListAccess, hasOrderKeeper: true, hasEngine: false, expected: .ignore),
        (status: .hidingUnavailable, hasOrderKeeper: true, hasEngine: true, expected: .ignore),
    ])
    func `a panel order goes to the engine or the order keeper only while Punkto is ready`(
        state: (status: PunktoModel.Status, hasOrderKeeper: Bool, hasEngine: Bool, expected: PunktoLifecycle.PanelOrder)
    ) {
        #expect(PunktoLifecycle.panelOrder(status: state.status, hasOrderKeeper: state.hasOrderKeeper, hasEngine: state.hasEngine) == state.expected)
    }

    @Test
    func `before launch finishes there's no model, so a panel order is ignored`() {
        #expect(PunktoLifecycle.panelOrder(status: nil, hasOrderKeeper: true, hasEngine: true) == .ignore)
    }

    @Test(arguments: [
        (hasEngine: false, released: false, expected: PunktoLifecycle.Quit.now),
        (hasEngine: false, released: true, expected: .afterRestoringOrder),
        (hasEngine: true, released: false, expected: .afterStoppingEngine(waitForApps: false)),
        (hasEngine: true, released: true, expected: .afterStoppingEngine(waitForApps: true)),
    ])
    func `quitting prepares the engine before showing apps`(
        state: (hasEngine: Bool, released: Bool, expected: PunktoLifecycle.Quit)
    ) {
        var steps: [String] = []
        let prepareEngine: (() -> Void)? = state.hasEngine ? { steps.append("prepare") } : nil
        let quit = PunktoLifecycle.quit(prepareEngine: prepareEngine) {
            steps.append("release")
            return state.released
        }
        #expect(steps == (state.hasEngine ? ["prepare", "release"] : ["release"]))
        #expect(quit == state.expected)
    }
}
