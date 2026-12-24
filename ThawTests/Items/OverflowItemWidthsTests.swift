//
//  OverflowItemWidthsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

/// The overflow width memo wrote UserDefaults.standard under a raw key that bypassed Defaults.store,
/// was never cleared, grew without bound and was rewritten whenever a width moved by a point.
@MainActor
@Suite("The overflow width memo", .serialized, .scratchDefaults)
struct OverflowItemWidthsTests {
    private let memory = "com.bjango.istatmenus.status:com.bjango.istatmenus.memory"
    private let network = "com.bjango.istatmenus.status:com.bjango.istatmenus.network"

    private var stored: [String: Double] {
        Defaults.dictionary(forKey: .overflowItemWidths) as? [String: Double] ?? [:]
    }

    /// Field, after a relaunch: iStat's memory and network readouts were concealed, never measured
    /// again, and were charged 24 each when they had measured 27 and 54.
    @Test("The memo survives a relaunch through Defaults.store, keyed by canonical identifier")
    func survivesRelaunch() {
        let before = OverflowItemWidths(persistent: true)
        _ = before.budgetWidth(for: memory, measured: 27)
        _ = before.budgetWidth(for: network, measured: 54)
        let relaunched = OverflowItemWidths(persistent: true)
        #expect(relaunched.budgetWidth(for: memory, measured: 2) == CGFloat(27))
        #expect(relaunched.rememberedWidth(for: network) == CGFloat(54))
        #expect(OverflowItemWidths().rememberedWidth(for: memory) == OverflowDeficits.nominalStatusItemWidth)
    }

    @Test("Widths are kept to whole points and written only when they move by two points or more")
    func roundsAndWritesOnRealChanges() {
        let widths = OverflowItemWidths(persistent: true)
        #expect(widths.budgetWidth(for: memory, measured: 26.6) == CGFloat(26.6))
        #expect(widths.rememberedWidth(for: memory) == CGFloat(27))
        #expect(stored[memory] == 27)
        _ = widths.budgetWidth(for: memory, measured: 28.2)
        #expect(widths.rememberedWidth(for: memory) == CGFloat(27))
        #expect(stored[memory] == 27)
        _ = widths.budgetWidth(for: memory, measured: 29)
        #expect(widths.rememberedWidth(for: memory) == CGFloat(29))
        #expect(stored[memory] == 29)
    }

    @Test("Clearing forgets every width, in memory and in the store")
    func clearForgets() {
        let widths = OverflowItemWidths(persistent: true)
        _ = widths.budgetWidth(for: memory, measured: 27)
        widths.clear()
        #expect(widths.rememberedWidth(for: memory) == OverflowDeficits.nominalStatusItemWidth)
        #expect(Defaults.object(forKey: .overflowItemWidths) == nil)
        #expect(OverflowItemWidths(persistent: true).rememberedWidth(for: memory) == OverflowDeficits.nominalStatusItemWidth)
    }

    @Test("At most 200 widths are kept, widths from earlier launches dropped first, never the newest")
    func capped() {
        let earlier = OverflowItemWidths(persistent: true)
        for index in 0 ..< 10 {
            _ = earlier.budgetWidth(for: "com.example.old:Item-\(index)", measured: 30)
        }
        let widths = OverflowItemWidths(persistent: true)
        for index in 0 ..< OverflowItemWidths.capacity {
            _ = widths.budgetWidth(for: "com.example.new:Item-\(index)", measured: 30)
        }
        #expect(stored.count == OverflowItemWidths.capacity)
        #expect(!stored.keys.contains { $0.hasPrefix("com.example.old") })
        let newest = "com.example.new:Item-\(OverflowItemWidths.capacity - 1)"
        #expect(widths.rememberedWidth(for: newest) == CGFloat(30))
    }

    @Test("A concealed item is charged the width it last measured, not a nominal item")
    func concealedItemsKeepTheirWidth() {
        let widths = OverflowItemWidths()
        #expect(widths.budgetWidth(for: "istat-cpu", measured: 64) == CGFloat(64))
        #expect(widths.budgetWidth(for: "istat-cpu", measured: 2) == CGFloat(64))
        #expect(widths.budgetWidth(for: "never-seen", measured: 2) == OverflowDeficits.nominalStatusItemWidth)
    }
}
