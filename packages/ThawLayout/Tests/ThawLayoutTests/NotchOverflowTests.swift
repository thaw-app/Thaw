//
//  NotchOverflowTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import MenuBarModel
import Testing
import ThawLayout

@Suite("Notch overflow keeps scattered groups whole")
struct NotchOverflowGroupTests {
    private static var controls: ControlUIDs {
        ControlUIDs(visible: "chevron", hidden: "H", alwaysHidden: "AH")
    }

    private static func plan(
        lane: [String],
        groups: [[String]],
        availableWidth: CGFloat
    ) -> LayoutSolver.NotchOverflowResult {
        var widths = Dictionary(uniqueKeysWithValues: lane.map { ($0, CGFloat(10)) })
        widths["chevron"] = 10
        return LayoutSolver.planNotchOverflow(
            desiredFiltered: lane + ["chevron", "H", "AH"],
            unmanagedUIDs: [],
            controlUIDs: controls,
            sectionMap: [:],
            uidWidths: widths,
            availableWidth: availableWidth,
            groups: MenuBarItemGroupPolicy.GroupSet(groups: groups)
        )
    }

    @Test("A group split by a singleton overflows whole, members in lane order")
    func scatteredGroupOverflowsWhole() {
        // Room for the chevron and two items: the trailing singleton and the
        // ungrouped item fit, the group anchored at the far left does not.
        let result = Self.plan(
            lane: ["a", "x", "b", "y", "c"],
            groups: [["a", "b", "c"]],
            availableWidth: 30
        )

        #expect(result.overflowUIDs == ["a", "b", "c"])
        #expect(result.groupsOverflowedWhole == [["a", "b", "c"]])
        #expect(result.updatedDesiredFiltered == ["x", "y", "chevron", "H", "a", "b", "c", "AH"])
    }

    @Test("A large lane of scattered groups plans in linear time with the same result", .timeLimit(.minutes(1)))
    func largeLaneOfScatteredGroups() {
        let groupCount = 20000
        let firsts = (0 ..< groupCount).map { "g\($0)-a" }
        let seconds = (0 ..< groupCount).map { "g\($0)-b" }
        let groups = (0 ..< groupCount).map { [firsts[$0], seconds[$0]] }
        let fittingGroups = 5

        let result = Self.plan(
            lane: firsts + seconds,
            groups: groups,
            availableWidth: 10 + CGFloat(fittingGroups * 20)
        )

        let overflowCount = groupCount - fittingGroups
        #expect(result.groupsOverflowedWhole == Array(groups.prefix(overflowCount)))
        #expect(result.overflowUIDs == Array(firsts.prefix(overflowCount)) + Array(seconds.prefix(overflowCount)))
        #expect(result.oversizedGroups.isEmpty)
    }
}

@Suite("Notch overflow oversized group check")
struct NotchOverflowOversizedTests {
    private static var controls: ControlUIDs {
        ControlUIDs(visible: "chevron", hidden: "H", alwaysHidden: "AH")
    }

    private static func plan(
        lane: [String],
        unmanaged: [String],
        widths: [String: CGFloat],
        groups: [[String]],
        availableWidth: CGFloat
    ) -> LayoutSolver.NotchOverflowResult {
        LayoutSolver.planNotchOverflow(
            desiredFiltered: lane + ["chevron", "H", "AH"],
            unmanagedUIDs: unmanaged,
            controlUIDs: controls,
            sectionMap: [:],
            uidWidths: widths.merging(["chevron": 10]) { $1 },
            availableWidth: availableWidth,
            groups: MenuBarItemGroupPolicy.GroupSet(groups: groups)
        )
    }

    @Test("A group that fits an empty bar but not beside the profile items stops the scan")
    func groupThatDoesNotFitStopsTheScan() {
        // Chevron 10 plus profile items 80 leaves 10 of 100. The group (20)
        // fits an empty bar, so it is not oversized: it overflows and the scan
        // stops, taking the smaller item to its left with it.
        let result = Self.plan(
            lane: ["s", "g1", "g2", "p1", "p2"],
            unmanaged: ["s", "g1", "g2"],
            widths: ["s": 5, "g1": 10, "g2": 10, "p1": 40, "p2": 40],
            groups: [["g1", "g2"]],
            availableWidth: 100
        )

        #expect(result.overflowUIDs == ["s", "g1", "g2"])
        #expect(result.oversizedGroups.isEmpty)
        #expect(result.updatedDesiredFiltered == ["p1", "p2", "chevron", "H", "s", "g1", "g2", "AH"])
    }

    @Test("A group wider than an empty bar overflows alone and the scan continues")
    func groupWiderThanEmptyBarIsSkipped() {
        // Chevron 10 plus the group (100) can never fit in 100.
        let result = Self.plan(
            lane: ["s", "g1", "g2", "p1"],
            unmanaged: ["s", "g1", "g2"],
            widths: ["s": 5, "g1": 50, "g2": 50, "p1": 40],
            groups: [["g1", "g2"]],
            availableWidth: 100
        )

        #expect(result.overflowUIDs == ["g1", "g2"])
        #expect(result.oversizedGroups == [["g1", "g2"]])
    }
}

@Suite("Notch overflow with dividers out of order")
struct NotchOverflowDividerOrderTests {
    @Test("Always Hidden ahead of Hidden leaves the layout as it is instead of crashing")
    func reversedDividersChangeNothing() {
        let order = ["a", "b", "AH", "x", "H", "y"]
        let sections = ["a": "visible", "b": "visible", "x": "alwaysHidden", "y": "hidden"]
        let result = LayoutSolver.planNotchOverflow(
            desiredFiltered: order,
            unmanagedUIDs: [],
            controlUIDs: ControlUIDs(visible: nil, hidden: "H", alwaysHidden: "AH"),
            sectionMap: sections,
            uidWidths: ["a": 40, "b": 40, "x": 40, "y": 40],
            availableWidth: 50
        )
        #expect(result.overflowUIDs.isEmpty)
        #expect(result.updatedDesiredFiltered == order)
        #expect(result.updatedSectionMap == sections)
    }
}
