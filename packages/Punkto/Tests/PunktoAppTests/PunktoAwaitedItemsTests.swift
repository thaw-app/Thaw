//
//  PunktoAwaitedItemsTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import PunktoApp
import Testing

@MainActor
struct PunktoAwaitedItemsTests {
    @Test
    func `looks go on until every awaited app has items, and assign only when one arrived`() async {
        var answers: [Set<String>] = [["a", "b"], ["a", "b"], ["b"], []]
        var slept = [Duration]()
        var assigns = 0
        await PunktoHider.awaitItems(
            waits: [.seconds(1), .seconds(2), .seconds(3), .seconds(4)],
            sleep: { slept.append($0) },
            awaited: { answers.removeFirst() },
            read: { true },
            assign: { assigns += 1 }
        )
        #expect(slept == [.seconds(1), .seconds(2), .seconds(3)])
        #expect(assigns == 2)
    }

    @Test(arguments: [[], ["a"]] as [Set<String>])
    func `no look assigns when nothing is awaited or the bar can't be read`(awaited: Set<String>) async {
        var slept = 0
        var assigns = 0
        await PunktoHider.awaitItems(
            waits: [.seconds(1), .seconds(2)],
            sleep: { _ in slept += 1 },
            awaited: { awaited },
            read: { false },
            assign: { assigns += 1 }
        )
        #expect(slept == awaited.count)
        #expect(assigns == 0)
    }
}
