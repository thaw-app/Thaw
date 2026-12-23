//
//  WorkshopTrayTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw

/// The Pocket's tray under a 24 pt bar on the fixture's 400 pt stage: it grows to 252 pt, so its rows hold 236 pt of
/// pictures. Each row is 30 pt high from 4 pt down, Always Hidden's folded row is 24 pt under a 1 pt hairline, and
/// the name line is 16 pt with 4 pt under it.
@MainActor
@Suite("Workshop tray")
struct WorkshopTrayTests {
    private typealias Fixture = WorkshopFixture
    private typealias Slot = WorkshopBar.Slot

    private static let pair: [(String, CGFloat)] = [("b", 20), ("g", 24)]
    /// Beta at x 84 to 104 and Gamma at 104 to 128 in a 136 pt tray, over Delta folded in Always Hidden.
    private static let small = tray(pair, alwaysHidden: [("d", 22)])
    /// Ten 30 pt apps: a0 to a6 from x 8 in the first row, a7 to a9 from x 128 in the second, in a 226 pt tray.
    private static let ten = tray(apps(10))

    private static func apps(_ count: Int) -> [(String, CGFloat)] {
        (0 ..< count).map { ("a\($0)", 30) }
    }

    private static func tray(
        _ hidden: [(String, CGFloat)],
        alwaysHidden: [(String, CGFloat)]? = nil,
        open: Bool = false,
        carried: Set<String> = [],
        gap: WorkshopBar.Gap? = nil
    ) -> WorkshopTray {
        var rows = [WorkshopRow(section: .hidden, ids: hidden.map(\.0))]
        if let alwaysHidden {
            rows.append(WorkshopRow(section: .alwaysHidden, ids: alwaysHidden.map(\.0)))
        }
        return WorkshopTray(
            rows: rows,
            widths: Dictionary(uniqueKeysWithValues: hidden + (alwaysHidden ?? [])),
            open: open ? [.alwaysHidden] : [],
            metrics: WorkshopTray.Metrics(barHeight: 24, stageWidth: Fixture.stageWidth),
            carried: carried,
            gap: gap
        )
    }

    private func minX(_ ids: [String], in tray: WorkshopTray) -> [CGFloat?] {
        ids.map { tray.frame(of: $0)?.minX }
    }

    @Test("Pictures keep their widths in menu bar order, ending at the tray's trailing side, and wrap into rows past its widest")
    func rows() {
        let tray = Self.ten
        #expect(tray.zones.first?.rows.map(\.ids) == [(0 ..< 7).map { "a\($0)" }, ["a7", "a8", "a9"]])
        #expect(tray.zones.first?.rows.map(\.minY) == [4, 34])
        #expect(minX(["a0", "a6", "a7", "a9"], in: tray) == [8, 188, 128, 188])
        #expect(tray.frame(of: "a8") == CGRect(x: 158, y: 37, width: 30, height: 24))
        #expect(tray.size == CGSize(width: 226, height: 84))
        #expect(tray.nameLine == CGRect(x: 0, y: 64, width: 226, height: 16))
    }

    @Test("A few apps keep the tray narrow but wide enough for its words, and an empty Hidden keeps one row that says so")
    func narrow() {
        #expect(Self.small.size == CGSize(width: 136, height: 79))
        #expect(minX(["b", "g"], in: Self.small) == [84, 104])
        let empty = Self.tray([])
        #expect(empty.size == CGSize(width: 136, height: 54))
        #expect(empty.zones.map(\.isEmpty) == [true])
        #expect(empty.slot(at: CGPoint(x: 60, y: 20), carried: []) == Slot(section: .hidden, before: nil))
    }

    @Test("Always Hidden folds under a hairline into one row, and opened shows its apps in rows of their own")
    func alwaysHidden() {
        let folded = Self.small
        #expect(folded.zones.map(\.frame) == [CGRect(x: 0, y: 0, width: 136, height: 34), CGRect(x: 0, y: 34, width: 136, height: 45)])
        #expect(folded.zones.last?.fold == CGRect(x: 0, y: 35, width: 136, height: 24))
        #expect(folded.zones.last?.rows.isEmpty == true)
        #expect(folded.order == ["b", "g"])

        let open = Self.tray(Self.pair, alwaysHidden: [("d", 22)], open: true)
        #expect(open.zones.last?.rows == [WorkshopTray.Row(minY: 59, ids: ["d"])])
        #expect(open.order == ["b", "g", "d"])
        #expect(open.size.height == 109)
    }

    @Test("A drop lands before the picture it is on, or the next on its trailing half, then the next row's first, and at the zone's end away from them")
    func slots() {
        let small = Self.small
        let slot = { (x: CGFloat, y: CGFloat, carried: Set<String>) in small.slot(at: CGPoint(x: x, y: y), carried: carried) }
        #expect(slot(90, 10, []) == Slot(section: .hidden, before: "b"))
        #expect(slot(100, 10, []) == Slot(section: .hidden, before: "g"))
        #expect(slot(120, 10, []) == Slot(section: .hidden, before: nil))
        #expect(slot(40, 10, []) == Slot(section: .hidden, before: nil))
        #expect(slot(90, 10, ["b"]) == Slot(section: .hidden, before: "g"))
        #expect(slot(40, 45, []) == Slot(section: .alwaysHidden, before: nil))
        #expect(slot(40, 70, []) == Slot(section: .alwaysHidden, before: nil))
        for point in [(-1, 10), (136, 10), (40, 79)] {
            #expect(slot(CGFloat(point.0), CGFloat(point.1), []) == nil, "\(point)")
        }
        #expect(Self.ten.slot(at: CGPoint(x: 222, y: 10), carried: []) == Slot(section: .hidden, before: "a7"))
    }

    @Test("The tray parts where a drag would land, and a carried app keeps no room")
    func parts() {
        let parted = Self.tray(Self.pair, gap: WorkshopBar.Gap(slot: Slot(section: .hidden, before: "g"), width: 30))
        #expect(minX(["b", "g"], in: parted) == [54, 104])
        let carried = Self.tray(Self.pair, carried: ["g"])
        #expect(carried.frame(of: "g")?.width == 0)
        #expect(carried.frame(of: "b")?.maxX == 128)
        let elsewhere = Self.tray(Self.pair, gap: WorkshopBar.Gap(slot: Slot(section: .visible, before: nil), width: 30))
        #expect(elsewhere == Self.tray(Self.pair))
    }

    @Test("Up and Down go to the nearest app in the row above or below, and stop at the top and bottom rows")
    func neighbours() {
        let tray = Self.ten
        #expect(tray.neighbour(of: "a8", .up) == "a5")
        #expect(tray.neighbour(of: "a5", .down) == "a8")
        #expect(tray.neighbour(of: "a0", .up) == nil)
        #expect(tray.neighbour(of: "a9", .down) == nil)

        var selection = WorkshopSelection()
        selection.click("a8", command: false, shift: false, in: tray.order)
        selection.step(.up, extending: false, in: tray.order, vertical: tray.neighbour)
        selection.step(.left, extending: false, in: tray.order, vertical: tray.neighbour)
        #expect(selection.lead == "a4")
        selection.step(.up, extending: false, in: tray.order, vertical: tray.neighbour)
        #expect(selection.lead == "a4")
    }

    @Test("The name line names the app under the pointer, else the one last chosen, only while it is in the tray")
    func names() {
        let tray = Self.small
        #expect(tray.named(pointer: "g", lead: "b") == "g")
        #expect(tray.named(pointer: "alpha", lead: "b") == "b")
        #expect(tray.named(pointer: nil, lead: "alpha") == nil)
    }

    @Test("The stage grows to hold the tray, never below its own height, and stays put outside the tray")
    func stageHeight() {
        #expect(Self.ten.stageHeight == WorkshopStage.height)
        let many = Self.tray(Self.apps(30))
        #expect(many.size.height == 174)
        #expect(many.stageHeight == 24 + 174 + WorkshopTray.margin)

        let hidden = (0 ..< 30).map { ItemsFixture.item("App \($0)", width: 30) }
        let source = Fixture.Source(Fixture.content([.visible: [Fixture.alpha], .hidden: hidden]))
        let model = source.model(style: .pocket)
        #expect(model.stageHeight == many.stageHeight)
        model.layout = .list
        #expect(model.stageHeight == WorkshopStage.height)
        #expect(source.model().stageHeight == WorkshopStage.height)
    }

    @Test("Larger text makes the tray's lines of words taller, and its rows of pictures stay at the bar's size")
    func textSize() {
        let large = WorkshopTray.Metrics(barHeight: 24, stageWidth: Fixture.stageWidth, textSize: .extraLarge)
        #expect(large.line == 21)
        #expect(large.foldHeight == 29)
        #expect(large.rowHeight == 30)
    }
}
