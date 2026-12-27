//
//  PunktoSectionContextTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import PlatformRuntimeKit
@testable import PunktoApp
import Synchronization
import Testing

/// The bar reads the section controller is given: one that fails or is cancelled keeps the last.
@MainActor
struct PunktoSectionContextTests {
    private func read(_ bundleID: String) -> [MenuBarItem] {
        [
            MenuBarItem(
                tag: MenuBarItemTag(namespace: .string(bundleID), title: "Item", windowID: nil, instanceIndex: 0),
                windowID: 1,
                ownerPID: 1,
                sourcePID: nil,
                bounds: CGRect(x: 10, y: 0, width: 24, height: 24),
                title: "Item",
                isOnScreen: true
            ),
        ]
    }

    /// A context whose walks return these reads in turn.
    private func context(walks: [[MenuBarItem]]) -> PunktoSectionContext {
        let pending = Mutex(walks)
        return PunktoSectionContext(walk: { pending.withLock { $0.isEmpty ? [] : $0.removeFirst() } })
    }

    private final class BarNotes: PunktoBarNotes {
        var layoutRefreshes = 0

        func noteRestrictionChange() {}
        func noteRevealHideTransition(active: Bool) {}
        func refreshLayoutAfterReveal() { layoutRefreshes += 1 }
    }

    @Test
    func `a settled reveal refresh reaches the order engine`() {
        let context = context(walks: [])
        let notes = BarNotes()
        context.barNotes = notes

        let runtimeContext: any RuntimeSectionContext = context
        runtimeContext.refreshLayoutAfterReveal()

        #expect(notes.layoutRefreshes == 1)
    }

    @Test
    func `a settled reveal refresh is safe without the order engine`() {
        let context = context(walks: [])
        let runtimeContext: any RuntimeSectionContext = context

        runtimeContext.refreshLayoutAfterReveal()

        #expect(context.barNotes == nil)
    }

    @Test
    func `a walk that finds nothing keeps the last read`() async {
        let context = context(walks: [read("com.example.a"), []])
        await context.requestCacheWalk()
        await context.requestCacheWalk()
        #expect(context.items == read("com.example.a"))
        #expect(context.completedLiveWalkGeneration == 1)
    }

    @Test
    func `a cancelled walk keeps the last read`() async {
        let context = context(walks: [read("com.example.a"), read("com.example.b")])
        await context.requestCacheWalk()
        let cancelled = Task { await context.requestCacheWalk() }
        cancelled.cancel()
        await cancelled.value
        #expect(context.items == read("com.example.a"))
        #expect(context.completedLiveWalkGeneration == 1)
    }
}
