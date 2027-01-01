//
//  SectionHidingOrderTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@MainActor
@Suite("Order of a section's parts as it shows and hides")
struct SectionHidingOrderTests {
    @MainActor
    private final class Bar {
        var hidden: [Set<String>] = []
        var dividerUpdates = 0
        var now = ContinuousClock.now
        var waits: [Duration] = []
        private var sleepers: [CheckedContinuation<Void, Never>] = []

        lazy var order = SectionHidingOrder(environment: .init(
            hideOwned: { [unowned self] in hidden.append($0) },
            updateDividers: { [unowned self] in dividerUpdates += 1 },
            now: { [unowned self] in now },
            sleep: { [weak self] in await self?.sleep($0) }
        ))

        private func sleep(_ duration: Duration) async {
            waits.append(duration)
            await withCheckedContinuation { sleepers.append($0) }
        }

        /// Lets the newest wait begin, then ends every wait so far.
        func finishWaits() async {
            await settle()
            sleepers.forEach { $0.resume() }
            sleepers = []
            await settle()
        }

        private func settle() async {
            for _ in 0 ..< 10 { await Task.yield() }
        }
    }

    @Test("The first delivery hides everything at once")
    func launch() {
        let bar = Bar()
        bar.order.deliver(["desktop"])
        #expect(bar.hidden == [["desktop"]])
        #expect(!bar.order.holdsDividers)
    }

    @Test("Thaw's items and dividers change after the apps, whether they go or come back", arguments: [["desktop"], []] as [Set<String>])
    func trailsTheApps(owned: Set<String>) async {
        let bar = Bar()
        bar.order.deliver(["always"])
        bar.order.deliver(owned)
        #expect(bar.hidden == [["always"]])
        #expect(bar.order.holdsDividers)

        await bar.finishWaits()
        #expect(bar.hidden == [["always"], owned])
        #expect(bar.waits == [.zero])
        #expect(!bar.order.holdsDividers)
        #expect(bar.dividerUpdates == 1)
    }

    @Test("A change written at once takes Thaw's items along before the next turn")
    func followsAtOnce() {
        let bar = Bar()
        bar.order.deliver(["desktop"])
        bar.order.follow {
            bar.now += .milliseconds(1)
            bar.order.deliver([])
            #expect(bar.hidden == [["desktop"]])
        }
        #expect(bar.hidden == [["desktop"], []])
        #expect(!bar.order.holdsDividers)
    }

    @Test("A change the kit holds back holds the dividers until it goes out")
    func heldChangeWaits() async {
        let bar = Bar()
        bar.order.deliver(["desktop"])
        bar.now += .milliseconds(200)
        bar.order.follow {}
        #expect(bar.order.holdsDividers)

        bar.order.deliver([])
        await bar.finishWaits()
        #expect(bar.hidden.last == [])
        #expect(bar.dividerUpdates == 1)
    }

    @Test("Without a change to wait for, nothing is held")
    func nothingToWaitFor() {
        let bar = Bar()
        bar.order.follow {}
        #expect(!bar.order.holdsDividers)
        bar.order.deliver([])
        bar.now += .seconds(2)
        bar.order.follow {}
        #expect(!bar.order.holdsDividers)
    }

    @Test("A held change does not leave the one before it half done")
    func changeDuringChange() async {
        let bar = Bar()
        bar.order.deliver([])
        bar.order.deliver(["desktop"])
        bar.order.follow {}
        #expect(bar.hidden.last == ["desktop"])

        await bar.finishWaits()
        #expect(bar.dividerUpdates == 1, "the first release was replaced")
    }

    @Test("Finishing leaves nothing for later")
    func finish() async {
        let bar = Bar()
        bar.order.deliver(["desktop"])
        bar.order.deliver([])
        bar.order.finish()
        #expect(bar.hidden == [["desktop"], []])
        #expect(!bar.order.holdsDividers)

        await bar.finishWaits()
        #expect(bar.dividerUpdates == 0)
    }
}
