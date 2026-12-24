//
//  OverflowAbsenteesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
@testable import Thaw
import ThawLayout

/// Field fixture, macOS 27.3, 05:12:51: the arrow at 1129.5 width 18, available 407.5, effective
/// 365.5, demand 292, nothing concealed, and 1Password in the recorded Visible order with no row in
/// any section of the cache.
@MainActor
@Suite("An item folded behind the overflow arrow that left the inventory")
struct OverflowAbsenteesTests {
    private static let onePassword = "com.1password.1password:Item-0"
    private static let iStat = "com.bjango.istatmenus.status"
    private let recorded = [
        "com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel",
        "com.stonerl.Thaw:Thaw.ControlItem.Visible",
        "com.apple.MenuBarAgent:av-module-pill-7E57AEA0-BD99-4C0F-B332-2C6156E2978E",
        onePassword,
        "\(iStat):\(iStat).memory", "\(iStat):\(iStat).network",
        "\(iStat):\(iStat).cpu", "\(iStat):\(iStat).weather", "\(iStat):\(iStat).sensors",
        "com.superduper.superwhisper:Item-0", "com.getdropbox.dropbox:Item-0", "com.kelvinshift.app:KelvinShift",
        "com.stonerl.Thaw.extra.timemachine:Thaw.Extra.TimeMachine",
        "com.apple.MenuBarAgent:com.apple.menuextra.wifi", "com.apphousekitchen.aldente-pro:Item-0",
        "com.apple.systemuiserver:com.apple.menuextra.TimeMachine",
    ]
    private let inventory: Set<String> = [
        "com.apple.MenuBarAgent:live-activity-pill-com.apple.ClockAngel",
        "com.stonerl.Thaw:Thaw.ControlItem.Visible",
        "\(iStat):\(iStat).cpu", "\(iStat):\(iStat).weather", "\(iStat):\(iStat).sensors",
        "com.superduper.superwhisper:Item-0", "com.getdropbox.dropbox:Item-0", "com.kelvinshift.app:KelvinShift",
        "com.apple.MenuBarAgent:com.apple.menuextra.wifi", "com.apphousekitchen.aldente-pro:Item-0",
        "com.apple.systemuiserver:com.apple.menuextra.TimeMachine",
    ]
    private let running: Set<String> = [
        "com.1password.1password", iStat, "com.superduper.superwhisper", "com.getdropbox.dropbox",
        "com.kelvinshift.app", "com.apphousekitchen.aldente-pro", "com.stonerl.Thaw",
    ]

    private func absentees(running: Set<String>? = nil, concealed: Set<String> = [], arrow: Bool = true, settled: Bool = true) -> [String] {
        FoldedAbsentees.identifiers(
            recordedVisible: recorded, inventory: inventory, runningBundleIDs: running ?? self.running,
            concealed: concealed, nativeOverflowActive: arrow, settled: settled
        )
    }

    @Test("1Password and iStat's folded readouts count, though iStat has readouts on the bar; Thaw's and Apple's items never do")
    func foldedItemsCount() {
        #expect(absentees() == [Self.onePassword, "\(Self.iStat):\(Self.iStat).memory", "\(Self.iStat):\(Self.iStat).network"])
    }

    @Test("A quit app, an arrow that is gone, or a bar that is moving counts nothing")
    func narrowEvidenceOnly() {
        #expect(!absentees(running: running.subtracting(["com.1password.1password"])).contains(Self.onePassword))
        #expect(absentees(arrow: false).isEmpty)
        #expect(absentees(settled: false).isEmpty)
    }

    /// Field, 08:06:50: Accessibility showed the arrow gone while the engine still reported it up
    /// through 08:06:57. The pass's fresh reading gates absentees, not the engine's late one.
    @Test("Absentees follow the pass's fresh arrow reading, not the engine's late one")
    func freshArrowReadingGates() {
        let manager = MenuBarItemManager()
        manager.host.isNativeHidingActive = { true }
        let controller = RecordingSectionController(order: [:])
        let lane = ["com.stonerl.Thaw:Thaw.ControlItem.Visible", "com.kelvinshift.app:KelvinShift"]
        defer { _ = manager.withFoldedAbsentees(lane, recorded: [], items: [], controller: controller, arrowUp: false, running: []) }
        // The double's engine reports no arrow, as the late engine did once the arrow came back.
        let up = manager.withFoldedAbsentees(lane, recorded: recorded, items: [], controller: controller, arrowUp: true, running: running)
        #expect(up.contains(Self.onePassword))
        controller.overflowHiddenIdentifiers = [Self.onePassword]
        let incomplete = manager.withFoldedAbsentees(
            lane, recorded: recorded, items: [], controller: controller,
            arrowUp: true, allowsNewAbsentees: false, running: running
        )
        #expect(Set(incomplete) == Set(lane + [Self.onePassword]))
        controller.overflowHiddenIdentifiers = []
        let gone = manager.withFoldedAbsentees(lane, recorded: recorded, items: [], controller: controller, arrowUp: false, running: running)
        #expect(gone == lane)
    }

    @Test("The running apps are read once a pass at most, and not at all when nothing recorded can count")
    func runningReadOnlyWhenNeeded() {
        var reads = 0
        let all = running
        func countedRunning() -> Set<String> {
            reads += 1
            return all
        }
        let present = FoldedAbsentees.identifiers(
            recordedVisible: recorded, inventory: Set(recorded), runningBundleIDs: countedRunning(),
            concealed: [], nativeOverflowActive: true, settled: true
        )
        #expect(present.isEmpty)
        #expect(reads == 0)
        let arrowDown = FoldedAbsentees.identifiers(
            recordedVisible: recorded, inventory: inventory, runningBundleIDs: countedRunning(),
            concealed: [], nativeOverflowActive: false, settled: true
        )
        #expect(arrowDown.isEmpty)
        #expect(reads == 0)
        let folded = FoldedAbsentees.identifiers(
            recordedVisible: recorded, inventory: inventory, runningBundleIDs: countedRunning(),
            concealed: [], nativeOverflowActive: true, settled: true
        )
        #expect(folded.count == 3)
        #expect(reads == 1)
    }

    @Test("Once concealed it stays counted after the arrow goes, so it is not handed back")
    func concealedStaysCounted() {
        #expect(absentees(concealed: [Self.onePassword], arrow: false) == [Self.onePassword])
    }

    @Test("The absentee rejoins the lane at its recorded slot, and the field plan conceals exactly it")
    func fieldPlanConcealsIt() {
        let laneIDs = [
            "com.stonerl.Thaw:Thaw.ControlItem.Visible",
            "\(Self.iStat):\(Self.iStat).cpu", "\(Self.iStat):\(Self.iStat).weather", "\(Self.iStat):\(Self.iStat).sensors",
            "com.superduper.superwhisper:Item-0", "com.getdropbox.dropbox:Item-0", "com.kelvinshift.app:KelvinShift",
            "com.apple.MenuBarAgent:com.apple.menuextra.wifi", "com.apphousekitchen.aldente-pro:Item-0",
        ]
        let lane = FoldedAbsentees.lane(laneIDs, inserting: [Self.onePassword], recorded: recorded)
        #expect(lane[1] == Self.onePassword)

        var widths: [String: CGFloat] = [
            laneIDs[0]: 23, laneIDs[1]: 64, laneIDs[2]: 46, laneIDs[3]: 22, laneIDs[4]: 31,
            laneIDs[5]: 26, laneIDs[6]: 28, laneIDs[7]: 22, laneIDs[8]: 30,
        ]
        #expect(widths.values.reduce(0, +) == CGFloat(292))
        widths[Self.onePassword] = OverflowDeficits.nominalStatusItemWidth

        // The bar drew everything else, so what it drew is the room there is.
        let budget: CGFloat = 292
        let groups = MenuBarItemGroupPolicy.GroupSet(groups: [Array(laneIDs[1 ... 3])])
        let overflow = LayoutSolver.planNotchOverflow(
            desiredFiltered: lane + ["H"],
            unmanagedUIDs: [],
            controlUIDs: ControlUIDs(visible: laneIDs[0], hidden: "H", alwaysHidden: nil),
            sectionMap: [:],
            uidWidths: widths,
            availableWidth: budget,
            groups: groups
        ).overflowUIDs
        #expect(overflow == [Self.onePassword])
    }

    /// Field, 06:20: the arrow up, cpu, weather and sensors concealed, memory and network folded and
    /// absent. Native hiding cannot switch iStat off while two of its readouts are Visible.
    @Test("A folded readout joins its app's group, so the whole app is concealed and nothing else")
    func foldedReadoutsJoinTheirGroup() {
        let memory = "\(Self.iStat):\(Self.iStat).memory"
        let network = "\(Self.iStat):\(Self.iStat).network"
        let readouts = [".cpu", ".weather", ".sensors"].map { "\(Self.iStat):\(Self.iStat)\($0)" }
        let laneIDs = ["com.stonerl.Thaw:Thaw.ControlItem.Visible"] + readouts + [
            Self.onePassword, "com.superduper.superwhisper:Item-0", "com.getdropbox.dropbox:Item-0",
            "com.kelvinshift.app:KelvinShift", "com.apple.MenuBarAgent:com.apple.menuextra.wifi",
            "com.apphousekitchen.aldente-pro:Item-0",
        ]
        let measured: [CGFloat] = [23, 57, 46, 22, 22, 31, 26, 28, 22, 30]
        var widths = Dictionary(uniqueKeysWithValues: zip(laneIDs, measured))
        #expect(widths.values.reduce(0, +) == CGFloat(307))
        widths[memory] = 27
        widths[network] = 54

        let found = FoldedAbsentees.identifiers(
            recordedVisible: recorded, inventory: Set(laneIDs), runningBundleIDs: running,
            concealed: Set(readouts), nativeOverflowActive: true, settled: true
        )
        #expect(found == [memory, network])
        let lane = FoldedAbsentees.lane(laneIDs, inserting: found, recorded: recorded)
        let groups = MenuBarItemGroupPolicy.GroupSet(groups: [readouts]).adding(foldedAbsentees: found, lane: laneIDs)
        #expect(groups.groups == [readouts + [memory, network]])

        // 426 available less the arrow and its allowance, then the 242 the deficit had reached.
        for budget in [CGFloat(384), CGFloat(242)] {
            let overflow = LayoutSolver.planNotchOverflow(
                desiredFiltered: lane + ["H"],
                unmanagedUIDs: [],
                controlUIDs: ControlUIDs(visible: laneIDs[0], hidden: "H", alwaysHidden: nil),
                sectionMap: [:],
                uidWidths: widths,
                availableWidth: budget,
                groups: groups
            ).overflowUIDs
            #expect(Set(overflow) == Set(readouts + [memory, network]))
        }
    }

    @Test("Any app with one item drawn and one folded is bound into a group of its own")
    func anyAppWithAFoldedItemHidesWhole() {
        let drawn = "com.example.twoitems:Item-0"
        let folded = "com.example.twoitems:Item-1"
        let lane = ["com.stonerl.Thaw:Thaw.ControlItem.Visible", drawn, "com.kelvinshift.app:KelvinShift"]
        let found = FoldedAbsentees.identifiers(
            recordedVisible: [drawn, folded, "com.kelvinshift.app:KelvinShift"], inventory: Set(lane),
            runningBundleIDs: ["com.example.twoitems", "com.kelvinshift.app"],
            concealed: [], nativeOverflowActive: true, settled: true
        )
        #expect(found == [folded])
        let groups = MenuBarItemGroupPolicy.GroupSet.empty.adding(foldedAbsentees: found, lane: lane)
        #expect(groups.groups == [[drawn, folded]])

        let overflow = LayoutSolver.planNotchOverflow(
            desiredFiltered: FoldedAbsentees.lane(lane, inserting: found, recorded: [drawn, folded, lane[2]]) + ["H"],
            unmanagedUIDs: [],
            controlUIDs: ControlUIDs(visible: lane[0], hidden: "H", alwaysHidden: nil),
            sectionMap: [:],
            uidWidths: [lane[0]: 23, drawn: 22, folded: 22, lane[2]: 28],
            availableWidth: 60,
            groups: groups
        ).overflowUIDs
        #expect(Set(overflow) == [drawn, folded])
    }

    @Test("An absentee whose app has nothing else in the lane stays a unit of its own")
    func absenteeWithoutSiblingsStaysAlone() {
        let readouts = [".cpu", ".weather"].map { "\(Self.iStat):\(Self.iStat)\($0)" }
        let groups = MenuBarItemGroupPolicy.GroupSet(groups: [readouts])
        #expect(groups.adding(foldedAbsentees: [Self.onePassword], lane: readouts) == groups)
        #expect(MenuBarItemGroupPolicy.GroupSet.empty.adding(foldedAbsentees: [Self.onePassword], lane: readouts) == .empty)
    }

    @Test("Standard hiding counts no absentee, since it hides items one by one")
    func standardCountsNone() {
        let manager = MenuBarItemManager()
        manager.host.isNativeHidingActive = { false }
        let lane = ["com.kelvinshift.app:KelvinShift"]
        let listed = manager.withFoldedAbsentees(
            lane, recorded: recorded, items: [], controller: RecordingSectionController(order: [:]), arrowUp: true, running: running
        )
        #expect(listed == lane)
        #expect(manager.foldedAbsenteeWidths().isEmpty)
    }

    @Test("An app that is switched off, or cannot be, has nothing behind the arrow")
    func leavesOutSwitchedOffApps() {
        let items = ["com.example.one:a", "com.example.two:b"]
        #expect(FoldedAbsentees.leavingOut(items, apps: ["com.example.one"]) == ["com.example.two:b"])
        #expect(FoldedAbsentees.leavingOut(items, apps: []) == items)
    }
}
