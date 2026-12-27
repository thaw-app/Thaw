//
//  LayoutDropRunnerTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

/// Drops made on a bar, with every step that reads or changes the menu bar recorded instead of run.
@MainActor
@Suite("Layout drops", .serialized, .scratchDefaults)
struct LayoutDropRunnerTests {
    private typealias World = LayoutEditorWorld

    /// The bar a drop is made on, and the menu bar behind it.
    @MainActor
    private final class Bar: LayoutEditSurface {
        var isStabilizing = false
        var badgeNeighbors: LayoutEdit<MenuBarItem>.BadgeNeighbors?
        var steps = [String]()
        /// What each move answers in turn; nil throws. Once they run out, moves succeed.
        var answers = [Bool?]()
        var live: [MenuBarItem] = []
        var onMove: (MenuBarItem, MoveDestination) -> Void = { _, _ in }

        func setDimmed(_ isDimmed: Bool) {
            steps.append(isDimmed ? "dim" : "undim")
        }

        func resetStabilizingStateIfNeeded() {
            steps.append("reset")
        }

        private func move(_ item: MenuBarItem, to destination: MoveDestination) throws -> Bool {
            steps.append("move")
            let answer = answers.isEmpty ? true : answers.removeFirst()
            guard let answer else { throw MenuBarItemManager.EventError.cannotComplete }
            if answer { onMove(item, destination) }
            return answer
        }

        var engine: LayoutEditEngine {
            LayoutEditEngine(
                move: { item, destination, _ in try self.move(item, to: destination) },
                seat: { _, _, _, commit in
                    self.steps.append("seat")
                    commit()
                },
                scheduleOrderApply: { _ in self.steps.append("apply") },
                refresh: { self.steps.append("refresh") },
                readLiveItems: { _ in
                    self.steps.append("read")
                    return self.live
                },
                dropStalePictures: { self.steps.append("clean") },
                recapture: { self.steps.append("recapture") },
                sleep: { duration in
                    // Only the watchdog waits this long, and the move that ends cancels it.
                    if duration > .seconds(5) { try await Task.sleep(for: .seconds(60)) }
                }
            )
        }
    }

    private let world = World()
    private let controller = RecordingSectionController()
    private let bar = Bar()
    private let items = ["A", "B", "C"].map { World.item($0) }

    private var appState: AppState {
        world.appState
    }

    private var runner: LayoutEditRunner {
        LayoutEditRunner(appState: appState, engine: bar.engine)
    }

    private var savedOrder: [String]? {
        controller.sectionOrderCalls.last?.1
    }

    init() {
        appState.menuBarManager.sectionController = controller
        appState.layoutUndo.groupsByEvent = false
    }

    private func ids(_ items: [MenuBarItem]) -> [String] {
        items.map(\.uniqueIdentifier)
    }

    /// Runs the edit as one undo step, until the bar has seen its last step.
    private func run(_ edit: LayoutEdit<MenuBarItem>, until last: String) async -> LayoutEditRunner.Outcome {
        appState.layoutUndo.beginUndoGrouping()
        defer { appState.layoutUndo.endUndoGrouping() }
        let outcome = runner.run(edit, on: bar) { [bar] in bar.steps.append("finish") }
        await yieldUntil { bar.steps.last == last }
        return outcome
    }

    /// C dropped in front of A and B.
    private func dropInFront(in section: MenuBarSection.Name) -> LayoutEdit<MenuBarItem> {
        .itemDrop(.init(item: items[2], order: [items[2], items[0], items[1]], place: 0, previousOrder: items, source: section, section: section))
    }

    /// The items as the menu bar shows them, left to right.
    private func onBar(_ order: [MenuBarItem]) -> [MenuBarItem] {
        order.enumerated().map { ItemsFixture.item($1.tag.title, tag: $1.tag, x: CGFloat($0 * 30 + 10)) }
    }

    @Test("A drop on a live section is retried once, saved in the order the bar took, and is one undo step", arguments: [MenuBarSection.Name.visible, .hidden])
    func liveReorder(section: MenuBarSection.Name) async {
        world.seat(items, in: section)
        controller.revealedSection = .hidden
        bar.answers = [nil, true]
        bar.live = onBar([items[2], items[0], items[1]])

        #expect(await run(dropInFront(in: section), until: "finish") == .moving)
        #expect(bar.steps == ["dim", "move", "refresh", "move", "read", "refresh", "clean", "recapture", "undim", "refresh", "finish"])
        #expect(savedOrder == ids([items[2], items[0], items[1]]))
        #expect(!bar.isStabilizing)
        #expect(appState.layoutUndo.undoActionName == LayoutBarKeyboard.moveActionName(items[2]))
        #expect(appState.layoutFeedback.refusal == nil)
    }

    @Test("A drop macOS puts back says so, and saves and records nothing", arguments: [[false, false], [nil, nil]] as [[Bool?]])
    func refusedReorder(answers: [Bool?]) async {
        world.seat(items)
        bar.answers = answers
        bar.live = onBar(items)

        #expect(await run(dropInFront(in: .visible), until: "finish") == .moving)
        #expect(bar.steps == ["dim", "move", "refresh", "move", "refresh", "read", "undim", "refresh", "finish"])
        #expect(controller.sectionOrderCalls.isEmpty)
        #expect(!bar.isStabilizing)
        let steps = bar.steps
        #expect(appState.layoutUndo.undoActionName.isEmpty)
        appState.layoutUndo.undo()
        #expect(controller.sectionOrderCalls.isEmpty && bar.steps == steps, "there is nothing to take back")
        #expect(appState.layoutFeedback.refusal?.title == ReorderDropOutcome.missedDrop(itemName: MenuBarItemDisplayName.displayName(for: items[2])).title)
    }

    @Test("A drop made while another move runs only lets go of the bar")
    func busyBar() async {
        world.seat(items)
        bar.isStabilizing = true
        #expect(await run(dropInFront(in: .visible), until: "finish") == .moving)
        #expect(bar.steps == ["finish"])
    }

    @Test("A drop that changes nothing on the bar moves nothing and keeps the saved places of items off it")
    func unchangedVisibleDrop() async {
        let offBar = World.item("Off")
        world.seat(items + [ItemsFixture.item("Off", tag: offBar.tag, isOnScreen: false)])
        controller.sectionItemOrder[.visible] = ids([items[0], offBar, items[1], items[2]])
        let edit = LayoutEdit<MenuBarItem>.ItemDrop(item: items[2], order: items, place: 2, previousOrder: items, source: .visible, section: .visible)

        #expect(await run(.itemDrop(edit), until: "refresh") == .accepted)
        #expect(bar.steps == ["refresh"])
        #expect(savedOrder == ids([items[0], offBar, items[1], items[2]]))
    }

    @Test("A drop within a concealed section saves the order at once, as one undo step")
    func concealedReorder() async {
        world.seat(items, in: .hidden)
        #expect(await run(dropInFront(in: .hidden), until: "refresh") == .accepted)
        #expect(bar.steps == ["apply", "refresh"])
        #expect(savedOrder == ids([items[2], items[0], items[1]]))
        #expect(appState.layoutUndo.undoActionName == LayoutBarKeyboard.moveActionName(items[2]))
    }

    @Test("A drop from another section is seated before it is assigned and ordered")
    func crossSectionDrop() async {
        world.seat(items)
        let edit = LayoutEdit<MenuBarItem>.ItemDrop(item: items[0], order: [items[0]], place: 0, previousOrder: items, source: .visible, section: .hidden)
        #expect(await run(.itemDrop(edit), until: "refresh") == .accepted)
        #expect(bar.steps == ["seat", "apply", "refresh"])
        #expect(controller.sectionAssignments.map(\.1) == ids([items[0]]))
        #expect(savedOrder == ids([items[0]]))
        #expect(appState.layoutUndo.canUndo)
    }

    @Test("A group goes to another section whole, by one of its items or by its handle", arguments: [true, false])
    func crossSectionGroup(byItem: Bool) async {
        let pair = World.pair()
        world.seat(pair)
        for identifier in ids(pair) {
            controller.itemSections[identifier] = .visible
            controller.authoredSections[identifier] = .visible
        }
        let edit: LayoutEdit<MenuBarItem> = byItem
            ? .itemDrop(.init(item: pair[0], order: [pair[0]], place: 0, source: .visible, section: .hidden))
            : .groupMove(.init(members: ids(pair), source: .visible, target: .hidden))
        #expect(await run(edit, until: "refresh") == .accepted)
        #expect(bar.steps == ["seat", "refresh"])
        #expect(controller.sectionOrderCalls.isEmpty, "a group lands in the section's stored order")
        #expect(appState.layoutUndo.undoActionName == String(localized: "Move Group"))
    }

    @Test("A drop the item can't make is refused before anything is saved")
    func refusals() {
        let divider = World.item(.hiddenControlItem)
        let drop = { (item: MenuBarItem, place: Int?) in
            LayoutEdit<MenuBarItem>.itemDrop(.init(item: item, order: items, place: place, source: .visible, section: .visible))
        }
        #expect(runner.run(drop(divider, 0), on: bar) == .refused)
        #expect(runner.run(drop(items[0], nil), on: bar) == .refused, "the bar no longer shows it")
        #expect(appState.layoutFeedback.refusal == nil)

        let anchored = World.item(MenuBarItemTag(namespace: .menuBarAgent, title: "live-activity-pill-1"))
        #expect(!anchored.isPhysicallyOrderable(experimentalSystemItemHiding: false))
        #expect(runner.run(drop(anchored, 0), on: bar) == .snappedBack)
        #expect(appState.layoutFeedback.refusal != nil)

        #expect(runner.run(.groupMove(.init(members: ["gone"], source: .visible, target: .hidden)), on: bar) == .refused)
        #expect(bar.steps.isEmpty && controller.sectionOrderCalls.isEmpty)
    }

    // MARK: Groups

    /// The first two items, grouped and dropped at a place in the order.
    private func groupDrop(at destination: Int, in section: MenuBarSection.Name = .visible) -> LayoutEdit<MenuBarItem> {
        .groupReorder(.init(members: ids([items[0], items[1]]), order: items, destination: destination, previousOrder: items, section: section))
    }

    @Test("A group dropped at the end of a live section is moved one item at a time, the last one first")
    func liveGroupReorder() async {
        world.seat(items)
        var moved = [String]()
        bar.onMove = { [appState] item, destination in
            moved.append(item.tag.title)
            var order = appState.itemManager.managedItems(for: .visible).filter { $0.tag != item.tag }
            let anchor = order.firstIndex { $0.tag == destination.targetItem.tag } ?? 0
            order.insert(item, at: destination.isRightward ? anchor + 1 : anchor)
            appState.itemManager.itemCache[.visible] = order
        }

        #expect(await run(groupDrop(at: 3), until: "finish") == .moving)
        #expect(moved == ["B", "A"])
        #expect(bar.steps == ["dim", "move", "refresh", "move", "refresh", "refresh", "undim", "finish"])
        #expect(savedOrder == ids([items[2], items[0], items[1]]))
        #expect(appState.layoutUndo.undoActionName == String(localized: "Move Group"))
        #expect(appState.layoutFeedback.refusal == nil)
    }

    @Test("A group macOS won't move keeps its new order, tries again in the background and says so")
    func stuckGroupReorder() async {
        world.seat(items)
        bar.answers = [false, nil]
        #expect(await run(groupDrop(at: 3), until: "finish") == .moving)
        #expect(bar.steps == ["dim", "move", "move", "apply", "refresh", "undim", "finish"])
        #expect(savedOrder == ids([items[2], items[0], items[1]]))
        #expect(appState.layoutFeedback.refusal != nil)
    }

    @Test("A group dropped in a concealed section saves its order; one dropped where it is, or with an item gone, does nothing")
    func concealedGroupReorder() async {
        #expect(runner.run(groupDrop(at: 1, in: .hidden), on: bar) == .accepted)
        let gone = LayoutEdit<MenuBarItem>.GroupReorder(members: ids([items[0]]) + ["gone"], order: items, destination: 3, section: .hidden)
        #expect(runner.run(.groupReorder(gone), on: bar) == .refused)
        #expect(controller.sectionOrderCalls.isEmpty)

        #expect(await run(groupDrop(at: 3, in: .hidden), until: "refresh") == .accepted)
        #expect(bar.steps == ["apply", "refresh"])
        #expect(savedOrder == ids([items[2], items[0], items[1]]))
    }

    // MARK: Destinations and values

    @Test("A move's stand-in anchors are the anchor's neighbours, then the Thaw icon; dividers are never one")
    func destinations() {
        let icon = World.item(.visibleControlItem)
        let bar = onBar([icon, items[0], items[1], items[2]])
        #expect(LayoutDropDestination.fallbacks(for: .leftOfItem(bar[2]), planningItems: bar.reversed(), experimentalSystemItemHiding: false)
            == [.rightOfItem(bar[1]), .leftOfItem(bar[3]), .rightOfItem(bar[0])])
        #expect(LayoutDropDestination.fallbacks(for: .leftOfItem(World.item("Gone")), planningItems: bar, experimentalSystemItemHiding: false).isEmpty)

        let beside = { LayoutDropDestination.besideNeighbor(ofItemAt: $0, in: bar, experimentalSystemItemHiding: false) }
        #expect(beside(0) == .leftOfItem(bar[1]))
        #expect(beside(3) == .rightOfItem(bar[2]))
        #expect(LayoutDropDestination.besideNeighbor(ofItemAt: 1, in: Array(bar.prefix(2)), experimentalSystemItemHiding: false) == nil)
    }

    @Test("The New Items badge goes beside its right neighbour, else its left, else to the section's own place")
    func badge() {
        let place = { (left: MenuBarItem?, right: MenuBarItem?) in
            runner.run(.newItemsBadge(.init(neighbors: .init(left: left, right: right), section: .hidden)))
            return appState.itemManager.newItemsPlacement.relation
        }
        #expect(place(items[0], items[1]) == .leftOfAnchor)
        #expect(place(items[0], nil) == .rightOfAnchor)
        #expect(place(nil, nil) == .sectionDefault)
    }

    @Test("Every drop survives the trip by identifier, and is dropped once an item it needs is gone")
    func resolved() throws {
        let folder = UUID()
        let edits: [LayoutEdit<String>] = [
            .move(.init(item: "a", source: .visible, target: .hidden)),
            .itemDrop(.init(item: "a", order: ["a", "b"], place: 0, previousOrder: ["b", "a"], source: .visible, section: .visible)),
            .groupReorder(.init(members: ["a", "b"], order: ["a", "b"], destination: 0, section: .hidden)),
            .folderMove(.init(folder: folder, hiddenOrder: ["a"], target: .hidden)),
            .newItemsBadge(.init(neighbors: .init(left: nil, right: "a"), section: .hidden)),
        ]
        let needNothing: [LayoutEdit<String>] = [
            .groupMove(.init(members: ["a"], source: .visible, target: .hidden)),
            .folderMove(.init(folder: folder, target: .visible)),
            .folderPlaces(inHiddenOrder: ["a"]),
            .newItemsBadge(.init(section: .hidden)),
        ]
        let received = try JSONDecoder().decode([LayoutEdit<String>].self, from: JSONEncoder().encode(edits + needNothing))
        #expect(received == edits + needNothing)

        let findAll: (String) -> String? = { $0 }
        let findAllButA: (String) -> String? = { $0 == "a" ? nil : $0 }
        #expect(received.compactMap { $0.resolved(findAll) } == received)
        #expect(edits.compactMap { $0.resolved(findAllButA) }.isEmpty)
        #expect(needNothing.compactMap { $0.resolved(findAllButA) } == needNothing)
    }
}
