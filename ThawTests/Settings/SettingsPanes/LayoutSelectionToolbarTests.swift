//
//  LayoutSelectionToolbarTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import Testing
@testable import Thaw

@MainActor
@Suite("Layout selection toolbar", .serialized, .scratchDefaults)
struct LayoutSelectionToolbarTests {
    private typealias World = LayoutEditorWorld

    /// Items selected across the given sections, whose moves are recorded and refused instead of run.
    @MainActor
    private final class Selected {
        let world = World()
        let selection = LayoutSelectionModel(announce: { _ in })
        var moves = [LayoutBatchMove]()

        init(_ sections: [MenuBarSection.Name: [String]]) {
            for (section, titles) in sections {
                let items = titles.map(World.item)
                world.seat(items, in: section)
                selection.update(items.map { LayoutSelection.Unit(memberIDs: [$0.uniqueIdentifier], isSelectable: true) }, in: section)
                for item in items {
                    selection.click(item.uniqueIdentifier, in: section, kind: .toggle)
                }
            }
            selection.makeMover = { _ in
                { [self] command in
                    moves.append(command)
                    return .refused(.moveRefused)
                }
            }
        }

        func toolbar() -> OffscreenRender<some View> {
            OffscreenRender(
                Text("Hint").layoutSelectionToolbar(selection).environment(world.appState),
                size: CGSize(width: 640, height: 60)
            )
        }
    }

    @Test("Several selected items get their count, a button per section they can all go to, and Group")
    func offersTheSelectionsActions() async throws {
        let selected = Selected([.visible: ["Alpha", "Beta"]])
        let toolbar = selected.toolbar()
        #expect(await toolbar.texts(once: "2 items selected").contains("2 items selected"))
        #expect(!toolbar.texts().contains("Hint"), "the toolbar stands in for the hint")
        let targets = LayoutSelectionActions(selection: selected.selection, appState: selected.world.appState).moveTargets()
        #expect(!targets.isEmpty && !targets.contains(.visible))
        for section in MenuBarSection.Name.allCases {
            let title = String(localized: LayoutSelectionToolbar.title(of: section))
            #expect(toolbar.elements(role: .button, label: title).isEmpty != targets.contains(section))
        }
        #expect(!toolbar.elements(role: .button, label: "Group").isEmpty)

        let target = try #require(targets.first)
        try toolbar.press(String(localized: LayoutSelectionToolbar.title(of: target)))
        for _ in 0 ..< 100 where selected.moves.isEmpty {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(selected.moves.map(\.section) == [target], "one batch for the whole selection")
        #expect(selected.moves.first?.placement == LayoutItemVisibility.placement(for: target))
    }

    @Test("Items in two sections can't be grouped, and Deselect All lets them go")
    func severalSections() async throws {
        let selected = Selected([.visible: ["Alpha"], .hidden: ["Beta"]])
        let toolbar = selected.toolbar()
        _ = await toolbar.texts(once: "2 items selected")
        #expect(toolbar.elements(role: .button, label: "Group").isEmpty)
        try toolbar.press("Deselect All")
        #expect(selected.selection.count == 0)
        await toolbar.settle { toolbar.texts().contains("Hint") }
        #expect(toolbar.texts().contains("Hint"), "the hint comes back")
    }
}
