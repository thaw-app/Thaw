//
//  CustomItemActionRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI
import UniformTypeIdentifiers

struct CustomItemActionRow: View {
    let action: CustomItemAction
    let showsTitle: Bool
    let canRemove: Bool
    let resolver: CustomItemActionResolver
    let change: (CustomItemAction) -> Void
    let remove: () -> Void

    @State private var isChoosing = false

    /// Opening the panel is its icon's job, so it is offered only to an action that already does it.
    private var kinds: [CustomItemAction.Kind] {
        CustomItemAction.Kind.allCases.filter { $0 != .panel || action.kind == .panel }
    }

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
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: action.kind.contentTypes) { result in
            if let url = try? result.get() {
                change(action.choosing(url))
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

extension CustomItemAction.Kind {
    /// What can be picked for it in an open panel.
    var contentTypes: [UTType] {
        self == .app ? [.application] : [.item]
    }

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
