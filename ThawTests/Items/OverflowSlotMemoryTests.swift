//
//  OverflowSlotMemoryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawLayout

@Suite("The overflow planner's Visible order")
struct OverflowSlotMemoryTests {
    private let authored = [
        "pill", "1password", "thaw", "av-pill", "cpu", "weather", "sensors", "memory", "network",
        "superwhisper", "dropbox", "kelvinshift", "wifi", "aldente", "timemachine",
    ]
    /// The record the field logged at 04:56:12 while the iStat group was concealed.
    private let reshuffled = [
        "pill", "1password", "thaw", "av-pill", "memory", "network", "superwhisper", "dropbox",
        "kelvinshift", "wifi", "aldente", "timemachine", "cpu", "weather", "sensors",
    ]
    private let concealed: Set<String> = ["1password", "cpu", "weather", "sensors"]

    @Test("A concealed group keeps its slot when the record moves it to the end")
    func concealedGroupKeepsItsSlot() {
        var memory = OverflowSlotMemory()
        let step14 = memory.plannerOrder(recorded: authored, concealed: [])
        #expect(step14 == authored)
        let step15 = memory.plannerOrder(recorded: authored, concealed: concealed)
        #expect(step15 == authored)
        let step16 = memory.plannerOrder(recorded: reshuffled, concealed: concealed)
        #expect(step16 == authored)
        let step17 = memory.plannerOrder(recorded: reshuffled, concealed: concealed)
        #expect(step17 == authored)
    }

    @Test("Items not concealed follow the record, so a drag still counts")
    func dragsStillCount() {
        var memory = OverflowSlotMemory()
        _ = memory.plannerOrder(recorded: authored, concealed: concealed)
        var dragged = authored.filter { $0 != "wifi" }
        dragged.insert("wifi", at: 3)
        let order = memory.plannerOrder(recorded: dragged, concealed: concealed)
        #expect(order == dragged)
    }

    @Test("Concealing a group and planning again conceals the same set")
    func replanConcealsTheSameSet() {
        let widths: [String: CGFloat] = [
            "1password": 20, "thaw": 23, "cpu": 64, "weather": 46, "sensors": 22, "superwhisper": 31,
            "dropbox": 26, "kelvinshift": 28, "wifi": 22, "aldente": 30,
        ]
        let lanes = Set(widths.keys)
        let groups = MenuBarItemGroupPolicy.GroupSet(groups: [["cpu", "weather", "sensors"]])
        func plan(_ order: [String]) -> [String] {
            let visible = order.filter { lanes.contains($0) && $0 != "thaw" }
            return LayoutSolver.planNotchOverflow(
                desiredFiltered: ["thaw"] + visible + ["H"],
                unmanagedUIDs: [],
                controlUIDs: ControlUIDs(visible: "thaw", hidden: "H", alwaysHidden: nil),
                sectionMap: [:],
                uidWidths: widths,
                availableWidth: 224,
                groups: groups
            ).overflowUIDs
        }
        var memory = OverflowSlotMemory()
        let first = plan(memory.plannerOrder(recorded: authored, concealed: []))
        #expect(Set(first) == concealed)
        let again = plan(memory.plannerOrder(recorded: reshuffled, concealed: Set(first)))
        #expect(again == first)
        // Control: the reshuffled record alone conceals a different set, as the field did at 04:56:08.
        #expect(plan(reshuffled) == ["1password", "superwhisper", "dropbox", "kelvinshift"])
    }

    /// Thaw's own mirror reinserts the concealed group after its recorded predecessor, so the
    /// record that reached the controller did not move it; the move happens past that hand-off.
    @MainActor
    @Test("The saved-order mirror keeps a concealed group in its Visible slot")
    func mirrorKeepsTheGroupSlot() {
        let istat = "com.bjango.istatmenus.status"
        let items = [
            ItemsFixture.item("1password", x: 1147.5, windowID: 1),
            ItemsFixture.item("thaw", x: 1180, windowID: 2),
            ItemsFixture.item("cpu", bundle: istat, x: 1197, windowID: 3),
            ItemsFixture.item("weather", bundle: istat, x: 1263, windowID: 4),
            ItemsFixture.item("sensors", bundle: istat, x: 1311, windowID: 5),
            ItemsFixture.item("superwhisper", x: 1333, windowID: 6),
            ItemsFixture.item("wifi", x: 1425, windowID: 7),
        ]
        let ids = items.map(\.uniqueIdentifier)
        let manager = MenuBarItemManager()
        manager.itemCache[.visible] = [items[1], items[5], items[6]]
        manager.itemCache[.hidden] = [items[0], items[2], items[3], items[4]]
        manager.authoredLayoutSourceOverride = AuthoredLayoutSource(sectionAssignment: [:], sectionItemOrder: [.visible: ids])
        let mirrored = manager.computeSectionOrder(from: manager.itemCache)[MenuBarSectionName.visible.rawValue] ?? []
        #expect(mirrored.filter(Set(ids).contains) == ids)
    }
}
