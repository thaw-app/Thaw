//
//  CustomMenuBarItemsSection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI
import UniformTypeIdentifiers

struct CustomMenuBarItemsSection: View {
    let customItems: CustomMenuBarItems

    var body: some View {
        ThawSection("Your items") {
            ForEach(customItems.items) { item in
                CustomMenuBarItemRow(item: item, customItems: customItems) { EmptyView() }
                Divider()
            }
            Button("Add Item") {
                customItems.add()
            }
            .buttonStyle(.settingsGlass)
            .disabled(!customItems.canAdd)
            .annotation("Puts up to four items of your own in the menu bar that open apps, files, links or Shortcuts.")
        }
        .thawAnimation(ThawMotion.settle, value: customItems.items.map(\.id))
        .settingsSearchAnchor("layout.yourItems")
    }
}

struct CustomMenuBarItemRow<Tools: View>: View {
    let item: CustomMenuBarItem
    let customItems: CustomMenuBarItems
    /// Controls before the remove button.
    @ViewBuilder let tools: Tools

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.base) {
            HStack(spacing: ThawSpacing.base) {
                TextField("Name", text: binding(\.name))
                    .textFieldStyle(.roundedBorder)
                ThawPicker("On click", selection: binding(\.click)) {
                    Text("Run the action").tag(CustomMenuBarItem.Click.runAction)
                    Text("Show a menu").tag(CustomMenuBarItem.Click.showMenu)
                }
                tools
                Button {
                    customItems.remove(id: item.id)
                } label: {
                    Image(systemName: "trash")
                        .hoverWashIcon()
                }
                .buttonStyle(.plain)
                .help("Remove this item")
                .accessibilityLabel("Remove this item")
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
            ForEach(item.activeActions) { action in
                CustomItemActionRow(
                    action: action,
                    showsTitle: item.click == .showMenu,
                    kinds: item.slot == nil ? CustomItemAction.Kind.allCases.filter { $0 != .panel } : CustomItemAction.Kind.allCases,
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
                .padding(.leading, ThawSpacing.inset)
            }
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

struct CustomItemActionRow: View {
    let action: CustomItemAction
    let showsTitle: Bool
    /// What the action can open. The panel's own items can't open the panel.
    let kinds: [CustomItemAction.Kind]
    let canRemove: Bool
    let resolver: CustomItemActionResolver
    let change: (CustomItemAction) -> Void
    let remove: () -> Void

    @State private var isChoosing = false

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            ThawPicker("Action", selection: Binding(
                get: { action.kind },
                set: { kind in change(CustomItemAction(id: action.id, kind: kind, title: action.title)) }
            )) {
                ForEach(kinds, id: \.self) { kind in
                    Text(kind.title).tag(kind)
                }
            }
            .labelsHidden()
            target
            if showsTitle {
                TextField("Menu title", text: binding(\.title), prompt: Text(verbatim: action.menuTitle))
                    .textFieldStyle(.roundedBorder)
            }
            if canRemove {
                Button(action: remove) {
                    Image(systemName: "minus.circle")
                        .hoverWashIcon()
                }
                .buttonStyle(.plain)
                .help("Remove this action")
                .accessibilityLabel("Remove this action")
            }
        }
        .padding(.leading, ThawSpacing.inset)
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: action.kind == .app ? [.application] : [.item]) { result in
            if let url = try? result.get() {
                change(Self.choosing(url, for: action))
            }
        }
    }

    @ViewBuilder
    private var target: some View {
        switch action.kind {
        case .app, .file:
            Button {
                isChoosing = true
            } label: {
                chosenLabel
            }
            .buttonStyle(.settingsGlass)
        case .link:
            TextField("Link", text: binding(\.target), prompt: Text(verbatim: "https://"))
                .textFieldStyle(.roundedBorder)
        case .shortcut:
            TextField("Shortcut name", text: binding(\.target))
                .textFieldStyle(.roundedBorder)
        case .panel:
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var chosenLabel: some View {
        if let url = chosenURL {
            Label {
                Text(verbatim: FileManager.default.displayName(atPath: url.path(percentEncoded: false)))
            } icon: {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path(percentEncoded: false)))
                    .resizable()
                    .frame(width: 16, height: 16)
            }
        } else if action.kind == .app {
            Text("Choose App…")
        } else {
            Text("Choose…")
        }
    }

    private var chosenURL: URL? {
        switch resolver.target(for: action) {
        case let .application(url): url
        case let .url(url) where action.kind == .file: url
        default: nil
        }
    }

    /// Apps by bundle identifier with the path as a fallback, files by path, so an export works on another Mac.
    static func choosing(_ url: URL, for action: CustomItemAction) -> CustomItemAction {
        var chosen = action
        let path = url.path(percentEncoded: false)
        if action.kind == .app {
            chosen.target = Bundle(url: url)?.bundleIdentifier ?? ""
            chosen.path = path
        } else {
            chosen.target = path
            chosen.path = nil
        }
        return chosen
    }

    private func binding(_ keyPath: WritableKeyPath<CustomItemAction, String>) -> Binding<String> {
        Binding(
            get: { action[keyPath: keyPath] },
            set: { value in
                var changed = action
                changed[keyPath: keyPath] = value
                change(changed)
            }
        )
    }
}

private extension CustomItemAction.Kind {
    var title: LocalizedStringKey {
        switch self {
        case .app: "App"
        case .file: "File or Folder"
        case .link: "Link"
        case .shortcut: "Shortcut"
        case .panel: "Your Items panel"
        }
    }
}
