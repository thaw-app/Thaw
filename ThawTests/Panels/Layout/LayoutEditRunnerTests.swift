//
//  LayoutEditRunnerTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

/// The edits Layout's views hand over, against a section controller that only records.
@MainActor
@Suite("Layout edits", .serialized, .scratchDefaults)
struct LayoutEditRunnerTests {
    private typealias World = LayoutEditorWorld

    private let world = World()
    private let controller = RecordingSectionController()
    private let items = ["A", "B", "C"].map { World.item($0) }

    private var appState: AppState {
        world.appState
    }

    private var ids: [String] {
        items.map(\.uniqueIdentifier)
    }

    init() {
        world.seat(items)
        world.appState.menuBarManager.sectionController = controller
        world.appState.layoutUndo.groupsByEvent = false
    }

    private func recorded<Result>(_ edit: () -> Result) -> Result {
        appState.layoutUndo.beginUndoGrouping()
        defer { appState.layoutUndo.endUndoGrouping() }
        return edit()
    }

    @Test("A keyboard reorder saves the order as one step, named after the item it moved")
    func reorder() {
        let order = [items[1], items[0], items[2]]
        let outcome = recorded {
            LayoutEditRunner(appState: appState).run(.reorder(.init(item: items[0], order: order, previousOrder: items, section: .visible)))
        }
        #expect(outcome == .accepted)
        #expect(controller.sectionOrderCalls.last?.1 == order.map(\.uniqueIdentifier))
        #expect(appState.layoutUndo.undoActionName == LayoutBarKeyboard.moveActionName(items[0]))
        appState.layoutUndo.undo()
        #expect(controller.sectionOrderCalls.last?.1 == ids)
    }

    @Test("A keyboard move the section refuses says why and leaves nothing to undo")
    func refusedMove() {
        let icon = World.item(.visibleControlItem)
        let edit: LayoutEdit<MenuBarItem> = .move(.init(item: icon, source: .visible, target: .hidden))
        #expect(LayoutEditRunner(appState: appState).run(edit) == .refused)
        #expect(appState.layoutFeedback.refusal != nil)
        #expect(!appState.layoutUndo.canUndo)
    }

    @Test("An edit sent by identifier runs on the items Layout lists now, and not at all once one is gone")
    func resolvesIdentifiers() throws {
        let sent: LayoutEdit<String> = .reorder(.init(item: ids[0], order: [ids[1], ids[0]], previousOrder: [ids[0], "gone", ids[1]], section: .visible))
        let received = try JSONDecoder().decode(LayoutEdit<String>.self, from: JSONEncoder().encode(sent))
        #expect(received == sent)

        let runner = LayoutEditRunner(appState: appState)
        #expect(runner.resolve(received) == .reorder(.init(
            item: items[0], order: [items[1], items[0]], previousOrder: [items[0], items[1]], section: .visible
        )))
        #expect(runner.resolve(.reorder(.init(item: ids[0], order: [ids[0], "gone"], previousOrder: [], section: .visible))) == nil)
        #expect(runner.resolve(.move(.init(item: "gone", source: .visible, target: .hidden))) == nil)
    }
}
