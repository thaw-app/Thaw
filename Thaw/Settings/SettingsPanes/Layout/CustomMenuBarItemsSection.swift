//
//  CustomMenuBarItemsSection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The user's own items in one list: all of them are in the panel, and up to four in the menu bar too.
struct CustomMenuBarItemsSection: View {
    let customItems: CustomMenuBarItems

    @State private var expanded: Set<UUID> = []
    @State private var pickedKind = CustomItemAction.Kind.app
    @State private var isPicking = false

    private var list: CustomItemList {
        customItems.list
    }

    var body: some View {
        ThawSection("Your items") {
            Toggle("Show panel icon", isOn: Binding(
                get: { list.panelIcon != nil },
                set: { customItems.apply(.setPanelIcon($0 ? .newPanelIcon() : nil)) }
            ))
            .disabled(list.panelIcon == nil && list.freeSlot == nil)
            .annotation("Opens a panel with all your items under the menu bar. A shortcut can open it too.")
            ForEach(list.groups) { group in
                if list.groups.count > 1 || !group.name.isEmpty {
                    CustomItemGroupHeader(group: group, customItems: customItems)
                }
                ForEach(group.items) { item in
                    CustomMenuBarItemRow(item: item, customItems: customItems, isExpanded: isExpanded(item.id))
                }
            }
            HStack(spacing: ThawSpacing.base) {
                addMenu
                if !list.items.isEmpty {
                    Button("Add Group") {
                        customItems.apply(.addGroup(.init()))
                    }
                    .buttonStyle(.settingsGlass)
                }
            }
            .annotation("Drag items to change their order or group. Up to four can be in the menu bar, counting the panel icon.")
        }
        .thawAnimation(ThawMotion.settle, value: list.groups.map { $0.items.map(\.id) })
        .thawAnimation(ThawMotion.settle, value: expanded)
        .fileImporter(
            isPresented: $isPicking,
            allowedContentTypes: pickedKind.contentTypes,
            allowsMultipleSelection: true
        ) { result in
            for url in (try? result.get()) ?? [] {
                add(.opening(url, as: pickedKind))
            }
        }
        .fileDialogDefaultDirectory(pickedKind == .app ? .applicationDirectory : nil)
        .settingsSearchAnchor("layout.yourItems")
    }

    private var addMenu: some View {
        Menu("Add Item") {
            Button("App…") { pick(.app) }
            Button("File or Folder…") { pick(.file) }
            Button("Link") { addOpen(.link) }
            Button("Shortcut") { addOpen(.shortcut) }
        }
        .menuStyle(.button)
        .buttonStyle(.settingsGlass)
        .fixedSize()
    }

    private func pick(_ kind: CustomItemAction.Kind) {
        pickedKind = kind
        isPicking = true
    }

    /// A link or a Shortcut is typed in, so its details open right away.
    private func addOpen(_ kind: CustomItemAction.Kind) {
        let item = CustomMenuBarItem.new(kind)
        add(item)
        expanded.insert(item.id)
    }

    private func add(_ item: CustomMenuBarItem) {
        customItems.apply(.addItem(item, newGroup: UUID()))
    }

    private func isExpanded(_ id: UUID) -> Binding<Bool> {
        Binding(
            get: { expanded.contains(id) },
            set: { isOpen in
                if isOpen {
                    expanded.insert(id)
                } else {
                    expanded.remove(id)
                }
            }
        )
    }
}

/// A group's name and options. An item dropped on it goes to the top of the group.
private struct CustomItemGroupHeader: View {
    let group: CustomItemList.Group
    let customItems: CustomMenuBarItems

    @State private var isTargeted = false

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            TextField(
                "Group name",
                text: Binding(get: { group.name }, set: { customItems.apply(.renameGroup(group.id, to: $0)) }),
                prompt: Text("Group name (optional)")
            )
            .labelsHidden()
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: 220)
            if group.items.isEmpty {
                Text("Drag items here")
                    .font(ThawType.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Menu {
                customItemMoveMenuButtons(moves: customItems.list.moves(ofGroup: group.id), apply: customItems.apply)
                Divider()
                Button("Ungroup") {
                    customItems.apply(.ungroup(group.id))
                }
            } label: {
                Label("Group options", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .fixedSize()
        }
        .contentShape(Rectangle())
        .modifier(CustomItemDropTarget(isTargeted: $isTargeted) { id in
            customItems.apply(.moveItem(id, to: group.id, before: group.items.first?.id))
        })
    }
}

/// Move Up and Move Down, for the menu of an item or a group.
@MainActor
@ViewBuilder
func customItemMoveMenuButtons(moves: CustomItemList.Moves, apply: @escaping (CustomItemListEdit) -> Void) -> some View {
    Button("Move Up") {
        moves.up.map(apply)
    }
    .disabled(moves.up == nil)
    Button("Move Down") {
        moves.down.map(apply)
    }
    .disabled(moves.down == nil)
}

/// Takes a dragged item, with a line above while it is over this row.
struct CustomItemDropTarget: ViewModifier {
    @Binding var isTargeted: Bool
    let drop: (UUID) -> Void

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                Capsule()
                    .fill(Color.accentColor)
                    .frame(height: 2)
                    .offset(y: -ThawSpacing.tight)
                    .opacity(isTargeted ? 1 : 0)
            }
            .dropDestination(for: String.self) { payloads, _ in
                guard let id = payloads.first.flatMap(UUID.init(uuidString:)) else { return false }
                drop(id)
                return true
            } isTargeted: {
                isTargeted = $0
            }
    }
}
