//
//  CustomMenuBarItemRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// One item: its icon, its name and what it opens. A click shows the rest.
struct CustomMenuBarItemRow: View {
    let item: CustomMenuBarItem
    let customItems: CustomMenuBarItems
    @Binding var isExpanded: Bool

    @State private var isTargeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.base) {
            summary
            if isExpanded {
                CustomMenuBarItemDetails(item: item, customItems: customItems)
                    .padding(.leading, ThawSpacing.inset)
            }
        }
    }

    private var summary: some View {
        HStack(spacing: ThawSpacing.base) {
            Button {
                isExpanded.toggle()
            } label: {
                Image(systemName: "chevron.right")
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .hoverWashIcon()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isExpanded ? "Hide the details of \(item.displayName)" : "Show the details of \(item.displayName)")
            icon
            Text(verbatim: item.displayName)
                .lineLimit(1)
            Text(verbatim: opens)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
            if item.slot != nil {
                Image(systemName: "menubar.rectangle")
                    .foregroundStyle(.secondary)
                    .help("In the menu bar")
                    .accessibilityLabel("In the menu bar")
            }
            Menu {
                optionsMenuButtons()
            } label: {
                Label("Options for \(item.displayName)", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .fixedSize()
        }
        .contentShape(Rectangle())
        .onTapGesture { isExpanded.toggle() }
        .draggable(item.id.uuidString)
        .modifier(CustomItemDropTarget(isTargeted: $isTargeted) { id in
            customItems.list.drop(id, on: item.id).map(customItems.apply)
        })
        .contextMenu { optionsMenuButtons() }
    }

    @ViewBuilder
    private var icon: some View {
        if let image = customItems.iconImage(for: item) {
            Image(nsImage: image)
                .resizable()
                .scaledToFit()
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
        }
    }

    /// What the name doesn't already say.
    private var opens: String {
        let titles = item.runnableActions.map(\.menuTitle).filter { $0 != item.displayName }
        return titles.formatted(.list(type: .and, width: .narrow))
    }

    @ViewBuilder
    private func optionsMenuButtons() -> some View {
        let list = customItems.list
        customItemMoveMenuButtons(moves: list.moves(ofItem: item.id), apply: customItems.apply)
        let others = list.groups.filter { group in !group.items.contains { $0.id == item.id } }
        if !others.isEmpty {
            Menu("Move to Group") {
                ForEach(others) { group in
                    Button {
                        customItems.apply(.moveItem(item.id, to: group.id, before: nil))
                    } label: {
                        group.name.isEmpty ? Text("Group without a name") : Text(verbatim: group.name)
                    }
                }
            }
        }
        Divider()
        Button("Remove", role: .destructive) {
            customItems.apply(.removeItem(item.id))
        }
    }
}

private struct CustomMenuBarItemDetails: View {
    let item: CustomMenuBarItem
    let customItems: CustomMenuBarItems

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.base) {
            ForEach(item.activeActions) { action in
                CustomItemActionRow(
                    action: action,
                    showsTitle: item.click == .showMenu,
                    canRemove: item.click == .showMenu && item.actions.count > 1,
                    resolver: customItems.runner.resolver,
                    change: { changed in update { $0.replaceAction(changed) } },
                    remove: { update { $0.actions.removeAll { $0.id == action.id } } }
                )
            }
            if item.click == .showMenu {
                Button("Add Action") {
                    update { $0.actions.append(CustomItemAction(kind: .app)) }
                }
                .buttonStyle(.settingsGlass)
            }
            TextField("Name", text: binding(\.name), prompt: Text(verbatim: item.displayName))
                .textFieldStyle(.roundedBorder)
            ThawPicker("On click", selection: binding(\.click)) {
                Text("Run the action").tag(CustomMenuBarItem.Click.runAction)
                Text("Show a menu").tag(CustomMenuBarItem.Click.showMenu)
            }
            MenuBarIconControls(
                title: "Icon",
                colorTitle: "Icon color",
                style: Binding(
                    get: { GroupFolders.Style(storedEntry: item.icon) },
                    set: { style in update { $0.icon = style.storedEntry } }
                ),
                fallbackSymbol: CustomMenuBarItem.defaultSymbol,
                appIcon: customItems.appIcon(for: item),
                usesAppIcon: binding(\.usesAppIcon)
            )
            if item.appAction != nil {
                Toggle("Show the app’s Dock badge", isOn: binding(\.showsAppBadge))
                    .help("Draws the app’s unread count or other badge on the item, as on its Dock icon.")
            }
            Toggle("Show in menu bar", isOn: Binding(
                get: { item.slot != nil },
                set: { customItems.apply(.setInMenuBar(item.id, $0)) }
            ))
            .disabled(item.slot == nil && customItems.list.freeSlot == nil)
            .help("Up to four can be in the menu bar, counting the panel icon.")
        }
    }

    private func binding<Value>(_ keyPath: WritableKeyPath<CustomMenuBarItem, Value>) -> Binding<Value> {
        Binding(
            get: { item[keyPath: keyPath] },
            set: { value in update { $0[keyPath: keyPath] = value } }
        )
    }

    private func update(_ change: (inout CustomMenuBarItem) -> Void) {
        customItems.edit(item.id, change)
    }
}
