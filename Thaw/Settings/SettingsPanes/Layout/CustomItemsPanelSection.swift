//
//  CustomItemsPanelSection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The panel's items by group, with no limit on how many.
struct CustomItemsPanelSection: View {
    let customItems: CustomMenuBarItems

    private var panel: CustomItemsPanelStore {
        customItems.panel
    }

    private var hasIcon: Bool {
        customItems.items.contains(where: \.opensPanel)
    }

    var body: some View {
        ThawSection("Panel") {
            ForEach(panel.contents.groups) { group in
                groupHeader(group)
                ForEach(group.items) { item in
                    CustomMenuBarItemRow(item: item, customItems: customItems) {
                        moveMenu(item, in: group)
                    }
                }
                Button("Add Item") {
                    panel.apply(.addItem(.new(.app), to: group.id))
                }
                .buttonStyle(.settingsGlass)
            }
            HStack(spacing: ThawSpacing.base) {
                Button("Add Group") {
                    panel.apply(.addGroup(.init(items: [.new(.app)])))
                }
                Button("Add Panel Icon") {
                    customItems.add(.panel)
                }
                .disabled(hasIcon || !customItems.canAdd)
            }
            .buttonStyle(.settingsGlass)
            .annotation("Shows all your items in one panel under the menu bar, with no limit. Open it with its icon, which takes one of the four places above, or with a shortcut.")
        }
        .thawAnimation(ThawMotion.settle, value: panel.contents.groups.map { $0.items.map(\.id) })
        .settingsSearchAnchor("layout.yourItemsPanel")
    }

    private func groupHeader(_ group: CustomItemsPanelContents.Group) -> some View {
        HStack(spacing: ThawSpacing.base) {
            TextField(
                "Group name",
                text: Binding(get: { group.name }, set: { panel.apply(.renameGroup(group.id, to: $0)) }),
                prompt: Text("Group name (optional)")
            )
            .textFieldStyle(.roundedBorder)
            Menu {
                moveButtons(panel.contents.moves(ofGroup: group.id))
                Divider()
                Button("Remove Group", role: .destructive) {
                    panel.apply(.removeGroup(group.id))
                }
            } label: {
                Label("Group options", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .fixedSize()
        }
    }

    private func moveMenu(_ item: CustomMenuBarItem, in group: CustomItemsPanelContents.Group) -> some View {
        Menu {
            moveButtons(panel.contents.moves(ofItem: item.id))
            let others = panel.contents.groups.filter { $0.id != group.id }
            if !others.isEmpty {
                Divider()
                ForEach(others) { other in
                    Button {
                        panel.apply(.moveItem(item.id, to: other.id, before: nil))
                    } label: {
                        other.name.isEmpty ? Text("Group without a name") : Text(verbatim: other.name)
                    }
                }
            }
        } label: {
            Label("Move Item", systemImage: "arrow.up.arrow.down")
                .labelStyle(.iconOnly)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .fixedSize()
        .help("Move Item")
    }

    @ViewBuilder
    private func moveButtons(_ moves: CustomItemsPanelContents.Moves) -> some View {
        Button("Move Up") {
            moves.up.map(panel.apply)
        }
        .disabled(moves.up == nil)
        Button("Move Down") {
            moves.down.map(panel.apply)
        }
        .disabled(moves.down == nil)
    }
}
