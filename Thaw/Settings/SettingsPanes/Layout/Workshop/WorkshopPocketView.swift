//
//  WorkshopPocketView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// Under the stage in the Pocket: the filter and the switch between the tray and lists, then a row kept for the
/// selection's toolbar, so it stays in view and nothing moves as it comes and goes. As lists, Hidden Items and Always
/// Hidden, folded while that section is on, follow under it.
struct WorkshopPocketView: View {
    @Bindable var model: WorkshopModel
    var focus: FocusState<WorkshopFocus?>.Binding

    var body: some View {
        let shown = model.pocketOrder
        VStack(alignment: .leading, spacing: ThawSpacing.base) {
            header
            WorkshopToolbar(model: model)
            if model.layout == .list {
                lists(shown)
                    .padding(.top, ThawSpacing.base)
                    .transition(.opacity)
            }
        }
        .onChange(of: shown.map(\.id)) { _, ids in
            model.selection.keep(only: Set(ids))
        }
        .modifier(WorkshopRightClicks(model: model))
    }

    private var header: some View {
        HStack(alignment: .center, spacing: ThawSpacing.inset) {
            Spacer(minLength: 0)
            SettingsFilterField(prompt: "Filter items", clearLabel: "Clear filter", text: $model.query)
                .frame(maxWidth: 200)
            ThawPillPicker(
                selection: Binding(get: { model.layout }, set: { layout in
                    withThawAnimation(ThawMotion.settle) {
                        model.layout = layout
                    }
                }),
                options: [
                    ThawPillPicker.Option(PanelAppListLayout.icons, title: "Show as Icons", systemImage: "square.grid.2x2"),
                    ThawPillPicker.Option(PanelAppListLayout.list, title: "Show as List", systemImage: "list.bullet"),
                ],
                showsTitles: false
            )
        }
    }

    private func lists(_ shown: [IconPaneApp]) -> some View {
        VStack(alignment: .leading, spacing: ThawSpacing.gutter) {
            VStack(alignment: .leading, spacing: ThawSpacing.inset) {
                Text("Hidden Items")
                    .font(ThawType.heading)
                    .accessibilityAddTraits(.isHeader)
                WorkshopCollectionView(model: model, section: .hidden, shown: shown, focus: focus)
            }
            .modifier(WorkshopDropArea(model: model, section: .hidden))
            if model.alwaysHiddenEnabled {
                VStack(alignment: .leading, spacing: ThawSpacing.inset) {
                    WorkshopFoldRow(model: model)
                    if model.isAlwaysHiddenOpen {
                        WorkshopCollectionView(model: model, section: .alwaysHidden, shown: shown, focus: focus)
                            .transition(.opacity)
                    }
                }
                .modifier(WorkshopDropArea(model: model, section: .alwaysHidden))
            }
        }
    }
}

/// Always Hidden folded under Hidden: its name and how many apps it holds, or how many the search finds in it. A
/// click opens or folds it. Small in the tray, as the tray labels its rows, and a heading over the lists.
struct WorkshopFoldRow: View {
    let model: WorkshopModel
    var isCompact = false

    var body: some View {
        let isOpen = model.isAlwaysHiddenOpen
        let count = model.foundCount(in: .alwaysHidden)
        Button {
            model.toggleAlwaysHidden()
        } label: {
            HStack(spacing: isCompact ? ThawSpacing.tight : ThawSpacing.base) {
                Image(systemName: "chevron.right")
                    .font(ThawType.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                Text(MenuBarSectionName.alwaysHidden.localized)
                    .font(isCompact ? ThawType.caption : ThawType.heading)
                    .foregroundStyle(isCompact ? HierarchicalShapeStyle.secondary : .primary)
                Text(count, format: .number)
                    .font(isCompact ? ThawType.caption.monospacedDigit() : ThawType.metric)
                    .foregroundStyle(isCompact ? HierarchicalShapeStyle.tertiary : .secondary)
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: IconPaneCard.alwaysHidden.spokenName(isFolded: !isOpen)))
        .accessibilityValue(Text(count, format: .number))
        .accessibilityAddTraits(.isHeader)
    }
}

/// Tells the model where a list is, for a drag to find it, and marks it as a place to let go while a drag it takes
/// is under way.
private struct WorkshopDropArea: ViewModifier {
    let model: WorkshopModel
    let section: MenuBarSectionName

    func body(content: Content) -> some View {
        content
            .background {
                if model.pocketAccepts(in: section) {
                    WorkshopDropMark(isTargeted: model.pocketDrop(in: section) != nil)
                        .padding(-ThawSpacing.base)
                        .transition(.opacity)
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WorkshopSpace.name)) } action: { frame in
                model.place(section, at: frame)
            }
            .onDisappear { model.place(section, at: nil) }
    }
}
