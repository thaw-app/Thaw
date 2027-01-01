//
//  ControlItemRecoveryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// An icon that is nowhere in the menu bar and notes what the recovery does to it.
@MainActor
private final class FakeIcon: RecoverableItem {
    var identifier = ControlItem.Identifier.visible
    var windowFrame: CGRect? = .zero
    var isAddedToMenuBar = true
    var showsThawIcon = true
    var placementBlock: ControlItem.PlacementBlock?
    var decision = ControlItem.RepublishDecision.republish(attempt: 1)
    var steps: [String] = []
    let diagLog = DiagLog(category: "ControlItemRecoveryTests")

    func requestMenuBarAgentPositionRefresh() -> Bool {
        steps.append("nudge")
        return true
    }

    func removeFromMenuBar() {
        steps.append("remove")
    }

    func addToMenuBar() {
        steps.append("add")
    }

    func redraw() {
        steps.append("redraw")
    }

    func republishIfUnseated() -> ControlItem.RepublishDecision {
        steps.append("republish")
        return decision
    }
}

/// Time that moves only when the test says so.
@MainActor
private final class ManualTime {
    private(set) var now = ContinuousClock.now
    private(set) var waits: [Duration] = []
    private var sleepers: [CheckedContinuation<Void, Never>] = []

    func sleep(_ duration: Duration) async {
        waits.append(duration)
        await withCheckedContinuation { sleepers.append($0) }
        // A cancelled wait ends without its time having passed.
        if !Task.isCancelled {
            now += duration
        }
    }

    /// Ends every wait there is and lets what follows run.
    func pass() async {
        let ended = sleepers
        sleepers = []
        ended.forEach { $0.resume() }
        await settle()
    }

    func settle() async {
        for _ in 0 ..< 20 {
            await Task.yield()
        }
    }
}

/// The steps that bring a missing icon back, on a fake icon and a clock the test moves.
@MainActor
@Suite("Control item recovery", .serialized)
struct ControlItemRecoveryTests {
    private static let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private static let seated = CGRect(x: 1400, y: 950, width: 30, height: 24)
    private static let cycle = ["nudge", "remove", "add", "redraw", "republish"]

    private final class System {
        var allowsThaw: Bool?
        var arrows: [CGRect] = []
    }

    private let icon = FakeIcon()
    private let time = ManualTime()
    private let system = System()
    private let recovery: ControlItemRecovery

    init() {
        ControlItemRepublishBudget.restore(for: .visible)
        recovery = ControlItemRecovery(item: icon, environment: .init(
            now: { [time] in time.now },
            sleep: { [time] in await time.sleep($0) },
            screenFrames: { [Self.screen] },
            systemAllowsThaw: { [system] in system.allowsThaw },
            overflowArrowFrames: { [system] in system.arrows },
            refreshMenuBarFullness: {}
        ))
    }

    /// Lets the time pass until the recovery waits out the long cooldown.
    private func exhaust() async {
        recovery.noteDegenerateFrame()
        await time.settle()
        for _ in 0 ..< 50 where time.waits.last != ControlItem.republishRearmCooldown {
            await time.pass()
        }
        #expect(time.waits.last == ControlItem.republishRearmCooldown)
    }

    @Test("Each step is tried in order, twice over, before the long wait")
    func climbsTheLadder() async {
        await exhaust()
        #expect(icon.steps == Self.cycle + Self.cycle)
        #expect(icon.placementBlock == .unknown)
        #expect(time.waits.dropLast().allSatisfy { $0 == .seconds(2) })
        await time.pass()
        #expect(icon.steps == Self.cycle + Self.cycle + ["republish"])
        recovery.stop()
        await time.pass()
    }

    @Test("An overflow arrow explains an icon that never landed")
    func namesAFullMenuBar() async {
        system.arrows = [CGRect(x: 800, y: 950, width: 20, height: 24)]
        await exhaust()
        #expect(icon.placementBlock == .menuBarFull)
        recovery.stop()
        await time.pass()
    }

    @Test("A display change during the long wait starts over at once")
    func displayChangeCutsTheLongWaitShort() async {
        await exhaust()
        recovery.resetOffBandRecovery()
        await time.settle()
        #expect(time.waits.last == .seconds(2))
        #expect(icon.placementBlock == nil)
        icon.steps = []
        let changed = time.now
        for _ in 0 ..< 10 where icon.steps.isEmpty {
            await time.pass()
        }
        #expect(icon.steps.first == "nudge")
        // Steps keep their distance, so the first one may still wait for it.
        #expect(changed.duration(to: time.now) <= ControlItem.offBandEscalationCooldown + .seconds(2))
        recovery.stop()
        await time.pass()
    }

    @Test("A display change with nothing spent changes nothing")
    func displayChangeWithFullBudget() async {
        recovery.resetOffBandRecovery()
        await time.settle()
        #expect(time.waits.isEmpty)
    }

    @Test("While macOS has Thaw switched off only the switch is watched")
    func watchesTheSwitch() async {
        system.allowsThaw = false
        await exhaust()
        await time.pass()
        #expect(icon.steps.isEmpty)
        #expect(icon.placementBlock == .deniedBySystem)
        system.allowsThaw = true
        await time.pass()
        #expect(icon.steps == ["republish"])
        recovery.stop()
        await time.pass()
    }

    @Test("An icon seated during the long wait ends the recovery")
    func seatedAgain() async {
        await exhaust()
        icon.windowFrame = Self.seated
        let waits = time.waits.count
        await time.pass()
        #expect(icon.placementBlock == nil)
        #expect(time.waits.count == waits)
        #expect(icon.steps == Self.cycle + Self.cycle)
    }

    @Test("An added icon without a window counts as missing, and one the user removed is left alone")
    func missingWindow() async {
        icon.windowFrame = nil
        await exhaust()
        icon.steps = []
        icon.decision = .exhausted
        await time.pass()
        #expect(icon.steps == ["republish"])
        icon.isAddedToMenuBar = false
        await time.pass()
        #expect(icon.steps == ["republish"])
        recovery.stop()
        await time.pass()
    }

    @Test("An icon that lands by itself is not touched")
    func landsByItself() async {
        recovery.noteDegenerateFrame()
        await time.settle()
        icon.windowFrame = Self.seated
        await time.pass()
        #expect(icon.steps.isEmpty)
        #expect(time.waits == [.seconds(2)])
    }

    @Test("Stopping cancels the next look")
    func stops() async {
        recovery.noteDegenerateFrame()
        await time.settle()
        recovery.stop()
        await time.pass()
        #expect(icon.steps.isEmpty)
        #expect(time.waits == [.seconds(2)])
    }

    @Test("A divider is never recovered")
    func ignoresDividers() async {
        icon.identifier = .hidden
        recovery.noteDegenerateFrame()
        await time.settle()
        #expect(time.waits.isEmpty)
    }
}
