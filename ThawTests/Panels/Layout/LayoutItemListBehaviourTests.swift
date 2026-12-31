//
//  LayoutItemListBehaviourTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw
import ThawUI

@MainActor
@Suite("Layout window list keys, drops and moves", .serialized, .scratchDefaults)
struct LayoutItemListBehaviourTests {
    private typealias World = LayoutEditorWorld
    private typealias Entry = LayoutBatchMoveSnapshot.Entry

    private static func entry(_ id: String, group: String? = nil) -> Entry {
        Entry(id: id, isControlItem: false, groupID: group, assignableSections: Set(MenuBarSectionName.allCases), reordersInVisible: true)
    }

    private static func units(_ ids: [String]) -> [LayoutSelection.Unit] {
        ids.map { LayoutSelection.Unit(memberIDs: [$0], isSelectable: true) }
    }

    // MARK: Keys

    @Test("The keys match the bars', plus Home, End and the page keys")
    func keyMap() {
        func command(_ key: KeyEquivalent, _ characters: String = "", _ modifiers: EventModifiers = []) -> LayoutItemListCommand? {
            LayoutItemListCommand.command(for: key, characters: characters, modifiers: modifiers)?.command
        }
        #expect(command(.downArrow) == .step(1))
        #expect(LayoutItemListCommand.command(for: .upArrow, characters: "", modifiers: .shift)?.extends == true)
        #expect(command(.pageDown) == .page(1))
        #expect(command(.pageUp) == .page(-1))
        #expect(command(.home) == .edge(first: true))
        #expect(command(.end) == .edge(first: false))
        #expect(command(.upArrow, "", .command) == .edge(first: true))
        #expect(command(.downArrow, "", .command) == .edge(first: false))
        #expect(command(.leftArrow, "", .option) == .nudge(left: true))
        #expect(command(.rightArrow, "", .option) == .nudge(left: false))
        #expect(command(.upArrow, "", .option) == .adjacentSection(up: true))
        #expect(command(.downArrow, "", .option) == .adjacentSection(up: false))
        #expect(command(KeyEquivalent("2"), "2", .command) == .sectionNumber(2))
        #expect(command(KeyEquivalent("a"), "a", .command) == .selectAll)
        #expect(command(KeyEquivalent("z"), "z", .command) == .undo)
        #expect(command(KeyEquivalent("Z"), "Z", [.command, .shift]) == .redo)
        #expect(command(.space) == .showEditor)
        #expect(command(.return) == .menu)
        #expect(command(.leftArrow) == nil, "plain left and right are the bars', not the list's")
        #expect(command(KeyEquivalent("a"), "a") == nil, "typing passes through")
        #expect(command(.leftArrow, "", [.option, .command]) == nil)
    }

    @Test("The keys step from the row they last landed on, with or without Shift")
    func stepStartFollowsTheHead() {
        // A fresh selection steps from the anchor.
        #expect(LayoutItemList.stepStart(head: nil, anchor: "B", changeCount: 1) == "B")
        // The row the keys last landed on starts the next extend past the first row,
        // and a plain arrow after Shift+arrow carries on from there, as in Finder.
        #expect(LayoutItemList.stepStart(head: ("C", 1), anchor: "B", changeCount: 1) == "C")
        // A selection change elsewhere, such as a click in the bars, puts the keys back on the anchor.
        #expect(LayoutItemList.stepStart(head: ("C", 1), anchor: "B", changeCount: 2) == "B")
    }

    @Test("A Shift-click in a filtered list selects only the rows it shows")
    func shiftClickStaysInTheShownRows() {
        let items = ["Alpha", "Beta", "Gamma"].map { World.item($0) }
        let ids = items.map(\.uniqueIdentifier)
        let selection = LayoutSelectionModel(announce: { _ in })
        selection.update(Self.units(ids), in: .visible)
        func row(_ index: Int) -> LayoutItemListRow {
            LayoutItemListRow(id: ids[index], item: items[index], name: items[index].displayName, ownerName: nil, section: .visible)
        }
        let alpha = row(0), gamma = row(2)
        // The filter hides Beta.
        let shown: Set = [ids[0], ids[2]]

        LayoutItemList.click(alpha, kind: .replace, shownRowIDs: { shown }, selection: selection)
        LayoutItemList.click(gamma, kind: .extend, shownRowIDs: { shown }, selection: selection)
        #expect(Set(selection.orderedItemIDs) == shown)
    }

    @Test("Escape empties the filter, then closes; ⌘W closes; a field being typed in keeps Escape")
    func windowKeys() {
        func action(_ code: KeyCode, _ characters: String = "", _ flags: NSEvent.ModifierFlags = [], filter: String = "", editing: Bool = false) -> LayoutDashboardKeys.Action? {
            LayoutDashboardKeys.action(keyCode: code, characters: characters, flags: flags, filterText: filter, isEditingText: editing)
        }
        #expect(action(.escape, filter: "bat") == .clearFilter)
        #expect(action(.escape) == .close)
        #expect(action(.escape, editing: true) == nil)
        #expect(action(.escape, filter: "bat", editing: true) == nil)
        #expect(action(.w, "w", .command) == .close)
        #expect(action(.w, "w", .command, editing: true) == .close)
        #expect(action(.w, "w") == nil)
        #expect(action(.escape, "", .shift) == nil)
    }

    // MARK: Placement

    @Test("⌥-arrows step one place, hold at the ends, and step over a group as one")
    func nudge() {
        let entries = [Self.entry("A"), Self.entry("G1", group: "g"), Self.entry("G2", group: "g"), Self.entry("X"), Self.entry("C")]
        #expect(LayoutItemListPlacement.nudge(["X"], in: entries, left: true) == .after("A"), "past the whole group")
        #expect(LayoutItemListPlacement.nudge(["X"], in: entries, left: false) == .after("C"))
        #expect(LayoutItemListPlacement.nudge(["A"], in: entries, left: true) == nil)
        #expect(LayoutItemListPlacement.nudge(["C"], in: entries, left: false) == nil)
        #expect(LayoutItemListPlacement.nudge(["A"], in: entries, left: false) == .after("G2"))
        #expect(LayoutItemListPlacement.nudge(["G1", "G2"], in: entries, left: true) == .start)
        #expect(LayoutItemListPlacement.nudge(["Q"], in: entries, left: true) == nil, "not in this section")
    }

    @Test("A drop on a row lands just left of it")
    func dropPlacement() {
        let order = ["A", "B", "C", "D"]
        #expect(LayoutItemListPlacement.drop(["D"], before: "B", in: order) == .after("A"))
        #expect(LayoutItemListPlacement.drop(["D"], before: "A", in: order) == .start)
        #expect(LayoutItemListPlacement.drop(["A"], before: "C", in: order) == .after("B"))
        #expect(LayoutItemListPlacement.drop(["B"], before: "B", in: order) == nil)
        #expect(LayoutItemListPlacement.drop(["Z"], before: "Q", in: order) == nil)
    }

    @Test("⌥↑, ⌥↓ and ⌘number pick the sections that are on")
    func sections() {
        let all: [MenuBarSectionName?] = [.visible, .hidden, .alwaysHidden]
        #expect(LayoutItemListPlacement.adjacent(to: .hidden, up: true, destinations: all) == .visible)
        #expect(LayoutItemListPlacement.adjacent(to: .hidden, up: false, destinations: all) == .alwaysHidden)
        #expect(LayoutItemListPlacement.adjacent(to: .visible, up: true, destinations: all) == nil)
        #expect(LayoutItemListPlacement.adjacent(to: .hidden, up: false, destinations: [.visible, .hidden, nil]) == nil)
        #expect(LayoutItemListPlacement.numbered(3, destinations: [.visible, .hidden, nil]) == nil)
        #expect(LayoutItemListPlacement.numbered(1, destinations: all) == .visible)
    }

    // MARK: Moves

    @MainActor
    private final class MoveRecord {
        var moves = [LayoutBatchMove]()
        var landed = [[String]]()
        var scrolledTo = [String]()
    }

    /// Three items in Visible and one in Hidden, and the moves the list asks for.
    @MainActor
    private struct ListFixture {
        let world = World()
        let visible: [String]
        let hidden: String
        let rows: [LayoutItemListRow]
        let model: LayoutDashboardModel
        let record: MoveRecord

        var selection: LayoutSelectionModel {
            model.selection
        }

        init() {
            let items = ["Alpha", "Beta", "Gamma"].map { World.item($0) }
            let delta = World.item("Delta")
            world.seat(items, in: .visible)
            world.seat([delta], in: .hidden)
            visible = items.map(\.uniqueIdentifier)
            hidden = delta.uniqueIdentifier
            rows = items.map { LayoutItemListRow(id: $0.uniqueIdentifier, item: $0, name: $0.displayName, ownerName: nil, section: .visible) }
            let record = MoveRecord()
            self.record = record
            let target = LayoutEditTarget(displayUUID: "D1", displayID: 1, spaceKey: "S1", displayName: "Display", spaceName: "Desktop 1")
            model = LayoutDashboardModel(undoManager: world.appState.layoutUndo, readTarget: { target })
            model.selection.makeMover = World.recordingSelection { record.moves.append($0) }.makeMover
        }

        /// Sends a key's command to the model as the pane does. Returns whether it was taken.
        @discardableResult
        func press(_ command: LayoutItemListCommand, extends: Bool = false, isEditable: Bool = true) -> Bool {
            model.perform(command, extends: extends, rows: rows, isEditable: isEditable, appState: world.appState) { record.scrolledTo.append($0) }
        }

        var actions: LayoutItemListActions {
            LayoutItemListActions(selection: selection, appState: world.appState, onMoved: noteLanded)
        }

        func noteLanded(_ ids: [String]) {
            record.landed.append(ids)
        }

        /// Selects these items, as the bars list them before any move.
        func select(_ ids: [String]) {
            selection.update(LayoutItemListBehaviourTests.units(visible), in: .visible)
            selection.update(LayoutItemListBehaviourTests.units([hidden]), in: .hidden)
            selection.select(ids)
        }

        /// The move action asks for, once it has landed.
        func move(_ action: () -> Void) async -> LayoutBatchMove? {
            let landed = record.landed.count
            action()
            await waitUntil { record.landed.count > landed }
            #expect(record.landed.count > landed, "the move is reported once it lands")
            return record.moves.last
        }
    }

    @Test("The keys walk, extend and page through the rows, and scroll to where they land")
    func keysMoveTheSelection() {
        let list = ListFixture()
        let ids = list.visible
        list.select([])
        list.press(.step(1))
        #expect(list.selection.orderedItemIDs == [ids[0]])
        list.press(.step(1), extends: true)
        list.press(.step(1), extends: true)
        #expect(list.selection.orderedItemIDs == ids, "Shift keeps growing the range past its second row")
        list.press(.edge(first: true))
        #expect(list.selection.orderedItemIDs == [ids[0]])
        list.model.pageSize = 2
        list.press(.page(1))
        #expect(list.selection.orderedItemIDs == [ids[2]])
        #expect(list.record.scrolledTo == [ids[0], ids[1], ids[2], ids[0], ids[2]])

        list.press(.selectAll)
        #expect(list.selection.orderedItemIDs == ids, "the item the list doesn't show stays out")
    }

    @Test("Space brings the item's editor forward, Escape empties the filter, and a key with nothing to act on passes through")
    func editorAndEscapeKeys() {
        let list = ListFixture()
        list.model.sidePane = .groups
        list.select([])
        #expect(!list.press(.showEditor))
        #expect(!list.press(.menu))
        #expect(list.model.sidePane == .groups)

        list.select([list.visible[0]])
        #expect(list.press(.showEditor))
        #expect(list.model.sidePane == .item)

        list.model.filterText = "al"
        #expect(list.press(.escape))
        #expect(list.model.filterText.isEmpty)
    }

    @Test("Away from the bar it edits, the list takes the keys that move items and moves nothing")
    func lockedKeys() async {
        let list = ListFixture()
        let ids = list.visible
        list.select([ids[1]])
        #expect(list.press(.nudge(left: true), isEditable: false))
        #expect(list.press(.sectionNumber(2), isEditable: false))
        #expect(!list.press(.menu, isEditable: false))

        #expect(list.press(.nudge(left: false)))
        await waitUntil { !list.record.moves.isEmpty }
        #expect(list.record.moves == [LayoutBatchMove(itemIDs: [ids[1]], section: .visible, placement: .after(ids[2]))])
    }

    @Test("A drag down the checkboxes moves the rows it passed in one batch, and none while the list is locked")
    func sweepMovesOneBatch() async {
        let list = ListFixture()
        let ids = list.visible
        let appState = list.world.appState
        list.select([])
        for (index, id) in ids.enumerated() {
            list.model.motion.rowSpans[id] = CGFloat(index * 10) ... CGFloat(index * 10 + 10)
        }
        list.model.sweepChanged(from: ids[0], to: 25, rows: list.rows, isEditable: false, appState: appState)
        #expect(list.model.motion.sweep == nil)

        list.model.sweepChanged(from: ids[0], to: 25, rows: list.rows, isEditable: true, appState: appState)
        #expect(list.model.motion.sweep?.covered == ids)
        list.model.sweepEnded(rows: list.rows, isEditable: true, appState: appState)
        #expect(list.model.motion.sweep == nil)
        await waitUntil { !list.record.moves.isEmpty }
        #expect(list.record.moves == [LayoutBatchMove(itemIDs: ids, section: .hidden, placement: .end)])
    }

    @Test("⌥-arrows move the selection one place, and ask for nothing at the left end or across sections")
    func nudgeMovesTheSelection() async {
        let list = ListFixture()
        let ids = list.visible
        list.select([ids[0]])
        list.actions.nudge(left: true)
        list.select([ids[1], list.hidden])
        list.actions.nudge(left: true)

        list.select([ids[1]])
        let left = await list.move { list.actions.nudge(left: true) }
        #expect(left == LayoutBatchMove(itemIDs: [ids[1]], section: .visible, placement: .start))
        #expect(list.record.moves.count == 1, "only the last one had somewhere to go")
        #expect(list.record.landed == [[ids[1]]], "the moved rows are reported, so the list can light them")

        list.select([ids[1]])
        let right = await list.move { list.actions.nudge(left: false) }
        #expect(right == LayoutBatchMove(itemIDs: [ids[1]], section: .visible, placement: .after(ids[2])))
    }

    @Test("⌥↑, ⌥↓ and ⌘number move the selection beside the other section's divider, and ask for nothing in its own")
    func sectionKeysMoveTheSelection() async {
        let list = ListFixture()
        let ids = list.visible
        list.select([ids[0]])
        list.actions.moveToAdjacentSection(up: true)
        list.actions.moveToSection(number: 1)
        list.actions.moveToSection(number: 9)
        list.select([])
        list.actions.moveToSection(number: 2)
        list.select([ids[0], list.hidden])
        list.actions.moveToAdjacentSection(up: false)

        list.select([ids[0]])
        let down = await list.move { list.actions.moveToAdjacentSection(up: false) }
        #expect(down == LayoutBatchMove(itemIDs: [ids[0]], section: .hidden, placement: .end))
        #expect(list.record.moves.count == 1, "nothing above asked for a move")

        list.select([ids[1], list.hidden])
        let shown = await list.move { list.actions.moveToSection(number: 1) }
        #expect(shown == LayoutBatchMove(itemIDs: [list.hidden, ids[1]], section: .visible, placement: .start), "a mixed selection can still be gathered")
    }

    @Test("Rows dropped on a row land before it, and on a heading in its section; a drop on itself or of unknown items is refused")
    func dropsMoveTheRows() async {
        let list = ListFixture()
        let ids = list.visible
        list.select([])
        let loaded = LayoutItemListDrop.load([]) { _ in }
        #expect(!loaded)
        #expect(!LayoutItemListDrop.drop(["some text"], before: list.rows[1], selection: list.selection, appState: list.world.appState))
        #expect(!LayoutItemListDrop.dropOnSection(["some text"], section: .hidden, selection: list.selection, appState: list.world.appState))
        #expect(!LayoutItemListDrop.drop([ids[1]], before: list.rows[1], selection: list.selection, appState: list.world.appState))

        let onRow = await list.move {
            let taken = LayoutItemListDrop.drop([ids[2]], before: list.rows[1], selection: list.selection, appState: list.world.appState, onMoved: list.noteLanded)
            #expect(taken)
        }
        #expect(onRow == LayoutBatchMove(itemIDs: [ids[2]], section: .visible, placement: .after(ids[0])))

        list.select([])
        let onHeading = await list.move {
            let taken = LayoutItemListDrop.dropOnSection([ids[0]], section: .hidden, selection: list.selection, appState: list.world.appState, onMoved: list.noteLanded)
            #expect(taken)
        }
        #expect(onHeading == LayoutBatchMove(itemIDs: [ids[0]], section: .hidden, placement: .end))
        #expect(list.record.moves.count == 2)
    }

    @Test("A list move speaks when it lands and keeps the moved items selected for the next key")
    func moveKeepsSelection() async {
        let world = World()
        let items = ["Alpha", "Beta"].map { World.item($0) }
        world.seat(items, in: .visible)
        let ids = items.map(\.uniqueIdentifier)
        let selection = World.recordingSelection { _ in }
        selection.update(Self.units(ids), in: .visible)
        selection.click(ids[1], in: .visible, kind: .replace)
        var landed = false
        LayoutItemVisibility.moveSelection(to: .hidden, selection: selection, appState: world.appState, keepsSelection: true) { _ in landed = true }
        await waitUntil { landed }
        #expect(landed)
        #expect(selection.orderedItemIDs.isEmpty, "cleared while the bars catch up")
        // The bars report the item in its new section.
        selection.update(Self.units([ids[0]]), in: .visible)
        selection.update(Self.units([ids[1]]), in: .hidden)
        #expect(selection.orderedItemIDs == [ids[1]])
        #expect(selection.anchorItemID == ids[1], "the keyboard keeps working from it")
        #expect(LayoutSelectionModel.movedAnnouncement(count: 1, to: .hidden) == "Moved 1 item to Hidden")
        #expect(LayoutSelectionModel.movedAnnouncement(count: 2, to: .visible) == "Moved 2 items to Visible")
    }

    @Test("A click drops a pending reselection, so a late bar update can't override it")
    func clickCancelsReselection() {
        let selection = LayoutSelectionModel(announce: { _ in })
        selection.update(Self.units(["A", "B"]), in: .visible)
        selection.reselect(["C"], in: .hidden)
        selection.click("A", in: .visible, kind: .replace)
        selection.update(Self.units(["C"]), in: .hidden)
        #expect(selection.orderedItemIDs == ["A"])
    }

    @Test("A right click and a Control-click ask for a row's menu; other clicks pass to the row")
    func menuClicks() {
        typealias MenuView = LayoutItemListMenuHost.MenuView
        #expect(MenuView.opensMenu(type: .rightMouseDown, modifiers: []))
        #expect(MenuView.opensMenu(type: .leftMouseDown, modifiers: [.control]))
        #expect(!MenuView.opensMenu(type: .leftMouseDown, modifiers: []))
        #expect(!MenuView.opensMenu(type: .leftMouseDown, modifiers: [.command]))
        #expect(!MenuView.opensMenu(type: .leftMouseUp, modifiers: [.control]))
    }

    @Test("Clearing or selecting drops a pending reselection too")
    func clearAndSelectCancelReselection() {
        let selection = LayoutSelectionModel(announce: { _ in })
        selection.update(Self.units(["A", "B"]), in: .visible)

        selection.reselect(["C"], in: .hidden)
        selection.clear()
        selection.update(Self.units(["C"]), in: .hidden)
        #expect(selection.orderedItemIDs.isEmpty, "Escape stays in force")

        selection.update(Self.units([]), in: .hidden)
        selection.reselect(["C"], in: .hidden)
        selection.select(["B"])
        selection.update(Self.units(["C"]), in: .hidden)
        #expect(selection.orderedItemIDs == ["B"])

        selection.update(Self.units([]), in: .hidden)
        selection.reselect(["C"], in: .hidden)
        selection.selectAll(among: ["A"])
        selection.update(Self.units(["C"]), in: .hidden)
        #expect(selection.orderedItemIDs == ["A"])
    }

    @Test("A drop selects what it carries; an empty one means the selection; unknown identifiers are refused")
    func dropSelects() {
        let selection = LayoutSelectionModel(announce: { _ in })
        selection.update(Self.units(["A", "B", "C"]), in: .visible)
        selection.click("A", in: .visible, kind: .replace)
        selection.click("C", in: .visible, kind: .toggle)
        #expect(LayoutItemListDrop.select([], in: selection) == ["A", "C"], "empty means the shared selection")
        #expect(LayoutItemListDrop.select(["C", "A"], in: selection) == ["A", "C"])
        #expect(LayoutItemListDrop.select(["B"], in: selection) == ["B"])
        #expect(LayoutItemListDrop.select(["some text"], in: selection) == nil)
    }

    @Test("Dragging an unselected row selects it alone and carries its identifier as the bars' drag type")
    func dragPayload() async {
        let selection = LayoutSelectionModel(announce: { _ in })
        selection.update(Self.units(["A", "B"]), in: .visible)
        selection.click("A", in: .visible, kind: .replace)
        let provider = LayoutItemListDrop.provider(for: "B", in: .visible, selection: selection)
        #expect(selection.orderedItemIDs == ["B"])
        #expect(LayoutItemListDrop.type.identifier == NSPasteboard.PasteboardType.layoutBarSelection.rawValue)
        let ids: [String] = await withCheckedContinuation { continuation in
            _ = LayoutItemListDrop.load([provider]) { continuation.resume(returning: $0) }
        }
        #expect(ids == ["B"])
    }

    // MARK: Window

    @Test("The subtitle reads the profile each time, so a Space that switches profile renames it")
    func liveProfileName() {
        var name: String? = "Work"
        let target = LayoutEditTarget(displayUUID: "D1", displayID: 1, spaceKey: "S1", displayName: "Display", spaceName: "Desktop 1")
        let model = LayoutDashboardModel(profileName: { name }, readTarget: { target })
        #expect(model.profileName == "Work")
        name = "Home"
        #expect(model.profileName == "Home")
    }

    @Test("Without a running backend, hiding isn't reported unavailable")
    func hidingUnavailable() {
        #expect(!InertSectionController().isHidingUnavailable)
    }
}

@MainActor
@Suite(.serialized, .scratchDefaults)
struct LayoutDisplayedItemsTests {
    private typealias World = LayoutEditorWorld

    private func shown(_ world: World, in section: MenuBarSection.Name = .visible) -> [MenuBarItem] {
        LayoutDisplayedItems.items(
            in: section,
            appState: world.appState,
            runningApplications: NSWorkspace.shared.runningApplications
        )
    }

    @Test
    func aSectionShowsItsItemsInOrder() {
        let world = World()
        let items = ["A", "B"].map(World.item)
        world.seat(items)

        #expect(shown(world) == items)
        #expect(shown(world, in: .hidden).isEmpty)
    }

    @Test("Layout leaves out Apple's item while Thaw's stand-in for it is running, and lists it again afterwards")
    func aReplacedOriginalGetsNoTile() {
        let world = World()
        let original = World.item(MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.airdrop"))
        let standIn = World.item(MenuBarItemTag(namespace: .string(SystemExtraStandIn.airDrop.bundleIdentifier), title: "Thaw.Extra.AirDrop"))
        world.seat([standIn, original], in: .hidden)
        let cache = world.appState.itemManager.itemCache

        let running = LayoutDisplayedItems.items(
            in: .hidden, from: cache, appState: world.appState, replacedOriginals: [original.canonicalIdentifier]
        )
        #expect(running == [standIn])

        let stopped = LayoutDisplayedItems.items(in: .hidden, from: cache, appState: world.appState, replacedOriginals: [])
        #expect(stopped == [standIn, original])
    }

    @Test
    func anItemWhoseAppHasQuitIsLeftOut() {
        let world = World()
        let running = World.item("Running")
        let quit = World.item(
            MenuBarItemTag(namespace: .string("com.example.Quit"), title: "Quit", instanceIndex: 0),
            ownerPID: 1
        )
        world.seat([quit, running])

        #expect(LayoutDisplayedItems.items(in: .visible, appState: world.appState, runningApplications: [.current]) == [running])
    }
}

@MainActor
@Suite("Layout window list at scale", .serialized, .scratchDefaults)
struct LayoutItemListPerformanceTests {
    private typealias World = LayoutEditorWorld

    /// 165 items over the three sections, about the most anyone has reported.
    private static func seat165(in world: World) {
        let items = (0 ..< 165).map { World.item("Item \($0)") }
        world.seat(Array(items[0 ..< 40]), in: .visible)
        world.seat(Array(items[40 ..< 120]), in: .hidden)
        world.seat(Array(items[120...]), in: .alwaysHidden)
    }

    private static let limit = Duration.milliseconds(100)

    /// The time of the first build under the limit, or of the fastest of twenty. Other suites run on the same
    /// machine at the same time, so an average follows how busy the machine is; one build only needs a quiet moment.
    private static func fastestBuild(_ build: () -> Void) -> Duration {
        let clock = ContinuousClock()
        var fastest = clock.measure(build)
        for _ in 1 ..< 20 where fastest >= limit {
            fastest = min(fastest, clock.measure(build))
        }
        return fastest
    }

    @Test("Building the list for 165 items stays fast")
    func buildTime() {
        let world = World()
        Self.seat165(in: world)
        _ = LayoutItemList.sections(appState: world.appState, query: "")
        let fastest = Self.fastestBuild { _ = LayoutItemList.sections(appState: world.appState, query: "") }
        #expect(fastest < Self.limit, "\(fastest) for the fastest build; the old list took about 25 ms")
    }

    @Test("While the query stays the same, a redraw doesn't match all over again")
    func filteredRedraw() {
        let world = World()
        Self.seat165(in: world)
        let first = LayoutItemList.sections(appState: world.appState, query: "item 1")
        var again = [LayoutItemListSection]()
        let fastest = Self.fastestBuild { again = LayoutItemList.sections(appState: world.appState, query: "item 1") }
        #expect(again == first)
        #expect(fastest < Self.limit, "\(fastest) for the fastest build; the old list took about 25 ms")
        #expect(LayoutItemList.sections(appState: world.appState, query: "item 99") != first, "a new query ranks again")
    }
}
