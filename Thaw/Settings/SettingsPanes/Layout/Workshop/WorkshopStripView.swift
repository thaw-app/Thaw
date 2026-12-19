//
//  WorkshopStripView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// Between the stage and the library, always the same height so choosing an app moves nothing: a summary while
/// nothing is chosen, else the chosen apps' Visibility, and for one app the item inspector the Layout bars open.
struct WorkshopStripView: View {
    static let height: CGFloat = 44
    static let icon: CGFloat = 24

    @Environment(AppState.self) private var appState
    let model: WorkshopModel
    var focus: FocusState<WorkshopFocus?>.Binding
    @State private var isEditing = false

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            switch model.strip {
            case let .summary(counts):
                summary(counts)
            case let .one(app, choice):
                WorkshopAppName(app: app)
                Spacer(minLength: ThawSpacing.base)
                pills(choice)
                more(for: app)
            case let .locked(app, reason):
                WorkshopAppName(app: app)
                Spacer(minLength: ThawSpacing.base)
                Text(verbatim: reason)
                    .font(ThawType.footnote)
                    .foregroundStyle(ThawInk.supporting)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
                more(for: app)
            case let .several(count, choice):
                Text("\(count) apps selected")
                    .font(ThawType.label)
                Spacer(minLength: ThawSpacing.base)
                pills(choice)
            }
        }
        .padding(.horizontal, ThawSpacing.inset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: Self.height)
        .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous))
    }

    private func summary(_ counts: [WorkshopStrip.Count]) -> some View {
        HStack(spacing: ThawSpacing.gutter) {
            ForEach(counts, id: \.section) { count in
                Label {
                    Text(Self.title(of: count))
                } icon: {
                    Image(systemName: IconPaneCard(count.section).systemImage)
                }
            }
        }
        .font(ThawType.footnote)
        .foregroundStyle(ThawInk.supporting)
    }

    /// Takes the keyboard from the library on Space or Return; the arrows pick a pill, Escape goes back.
    private func pills(_ choice: WorkshopChoice) -> some View {
        ThawPillPicker(
            selection: Binding(get: { choice.shared }, set: { section in
                if let section {
                    model.run(choice.change(to: section, in: model.content))
                }
            }),
            options: choice.sections.map { ThawSegment(Optional($0), title: $0.localized) }
        )
        .accessibilityLabel(Text("Visibility"))
        .focusable(interactions: .edit)
        .focused(focus, equals: .strip)
        .onKeyPress(keys: [.leftArrow, .rightArrow]) { press in
            if let section = choice.neighbour(press.key == .leftArrow ? -1 : 1) {
                model.run(choice.change(to: section, in: model.content))
            }
            return .handled
        }
        .onKeyPress(.escape) {
            focus.wrappedValue = .library
            return .handled
        }
    }

    private func more(for app: IconPaneApp) -> some View {
        Button {
            isEditing = true
        } label: {
            Label("Edit", systemImage: "ellipsis")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.settingsGlass)
        .help("Edit")
        .popover(isPresented: $isEditing, arrowEdge: .bottom) {
            LayoutBarItemInspector(
                item: app.item,
                section: app.section,
                orderedItems: model.items(in: app.section),
                appState: appState,
                onClose: { showsAllActions in
                    // Closes the inspector first, so it can't swallow the click that dismisses the menu.
                    isEditing = false
                    if showsAllActions { WorkshopItemMenu.show(for: app, model: model, appState: appState) }
                }
            )
        }
    }

    /// Spelled out per section, so each is one string to translate with its own plural forms.
    static func title(of count: WorkshopStrip.Count) -> LocalizedStringResource {
        switch count.section {
        case .visible: "\(count.count) apps visible"
        case .hidden: "\(count.count) apps hidden"
        case .alwaysHidden: "\(count.count) apps always hidden"
        }
    }
}

/// The item menu the Layout bars open on a right click, with grouping and the rest of an item's actions.
enum WorkshopItemMenu {
    /// On the next turn, once whatever asked for it has closed.
    static func show(for app: IconPaneApp, model: WorkshopModel, appState: AppState) {
        let orderedItems = model.items(in: app.section)
        Task { @MainActor in
            LayoutBarItemMenu.menu(subject: .item(app.item), section: app.section, orderedItems: orderedItems, appState: appState)?
                .popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }
}
