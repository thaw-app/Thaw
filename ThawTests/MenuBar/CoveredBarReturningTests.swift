//
//  CoveredBarReturningTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw
import ThawAXCore

@Suite("Whether the items that made room are back on the bar")
struct CoveredBarReturningTests {
    private typealias Entry = MenuBarAgentWindow.Entry

    private let bundles: [pid_t: String] = [1: "com.example.one", 2: "com.example.monitor"]

    private func entry(_ owner: pid_t, _ x: CGFloat, _ width: CGFloat = 24, arrow: Bool = false) -> Entry {
        Entry(ownerPID: owner, frame: CGRect(x: x, y: 0, width: width, height: 33), isOverflowIndicator: arrow)
    }

    private func areDrawn(_ identifiers: Set<String>, _ entries: [Entry]) -> Bool {
        CoveredBar.areDrawn(identifiers, in: entries, bundle: { bundles[$0] })
    }

    @Test("Each app needs as many items as it handed back")
    func counted() {
        let returning: Set = ["com.example.one:Item-0", "com.example.monitor:cpu", "com.example.monitor:memory"]
        #expect(areDrawn(returning, [entry(1, 100), entry(2, 130), entry(2, 160)]))
        #expect(!areDrawn(returning, [entry(1, 100), entry(2, 130)]))
        #expect(!areDrawn(returning, [entry(2, 130), entry(2, 160)]))
    }

    @Test("A program without a bundle ID counts by its process name")
    func unbundled() {
        let name: (pid_t) -> String? = { $0 == 7 ? "StatusItemTest" : nil }
        #expect(CoveredBar.areDrawn(["StatusItemTest:Item-0"], in: [entry(7, 100)], bundle: name))
        #expect(!CoveredBar.areDrawn(["StatusItemTest:Item-0"], in: [entry(8, 100)], bundle: name))
        #expect(RevealRoomPlan.switchedOff(
            drawnVisible: ["StatusItemTest:Item-0", "com.apple.controlcenter:Clock"],
            clickedApp: "com.example.one", concealed: [], room: .init(need: 40, free: 0, arrowUp: false)
        ) == ["StatusItemTest:Item-0"])
    }

    @Test("A sliver is not drawn yet, and with macOS's arrow up nobody can tell")
    func unsettled() {
        #expect(!areDrawn(["com.example.one:Item-0"], [entry(1, 100, 1)]))
        #expect(!areDrawn(["com.example.one:Item-0"], [entry(1, 100), entry(9, 80, arrow: true)]))
    }
}
