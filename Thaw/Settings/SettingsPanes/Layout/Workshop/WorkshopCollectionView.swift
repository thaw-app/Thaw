//
//  WorkshopCollectionView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// One of the Pocket's lists under the stage: a hidden section's apps in menu bar order, chosen, dragged and moved
/// as in the library. While a drag is over it, a mark shows where the apps would land.
struct WorkshopCollectionView: View {
    let model: WorkshopModel
    let section: MenuBarSectionName
    /// Every app the Pocket shows, which a Shift-click runs along and a menu's selection comes from.
    let shown: [IconPaneApp]
    var focus: FocusState<WorkshopFocus?>.Binding

    var body: some View {
        let apps = model.pocketApps(in: section)
        let order = apps.map(\.id)
        let marks = WorkshopInsertion(drop: model.pocketDrop(in: section), order: order, carried: model.drag?.ids ?? [])
        VStack(spacing: 0) {
            ForEach(apps) { app in
                WorkshopAppRow(model: model, app: app, isLead: isLead(app), isCarried: model.drag?.ids.contains(app.id) == true)
                    .overlay(alignment: .top) {
                        WorkshopInsertionMark()
                            .opacity(marks.isBefore(app.id) ? 1 : 0)
                    }
                    .overlay(alignment: .bottom) {
                        WorkshopInsertionMark()
                            .opacity(marks.isAfter(app.id) ? 1 : 0)
                    }
                    .modifier(WorkshopCollectionCell(model: model, app: app, section: section, shown: shown, focus: focus))
            }
        }
        .frame(maxWidth: .infinity, minHeight: apps.isEmpty ? WorkshopLibrary.cell : 0, alignment: .topLeading)
        .overlay {
            if apps.isEmpty {
                Group {
                    if model.searched.isEmpty {
                        Text("Drag apps here")
                    } else {
                        Text("No apps match")
                    }
                }
                .font(ThawType.detail)
                .foregroundStyle(.secondary)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { model.selection.clear() }
        .focusable(interactions: .edit)
        .focusEffectDisabled()
        .focused(focus, equals: .collection(section))
        .modifier(WorkshopKeys(model: model, order: order, columns: 1, focus: focus))
    }

    private func isLead(_ app: IconPaneApp) -> Bool {
        focus.wrappedValue == .collection(section) && model.selection.lead == app.id
    }
}

/// A row's gestures and menus, and where it was laid out, for a drag to find the app it is let go on.
private struct WorkshopCollectionCell: ViewModifier {
    let model: WorkshopModel
    let app: IconPaneApp
    let section: MenuBarSectionName
    let shown: [IconPaneApp]
    var focus: FocusState<WorkshopFocus?>.Binding

    func body(content: Content) -> some View {
        content
            .modifier(WorkshopAppInteractions(model: model, app: app, section: section, apps: shown, place: .collection(section), focus: focus))
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(WorkshopSpace.name)) } action: { frame in
                model.place(cell: app.id, in: section, at: frame)
            }
            .onDisappear { model.place(cell: app.id, in: section, at: nil) }
    }
}

/// Where a drag over a list would land, as the rows mark it: before an app, or after the last one.
nonisolated struct WorkshopInsertion: Equatable {
    let drop: WorkshopBar.Slot?
    let order: [String]
    let carried: Set<String>

    func isBefore(_ id: String) -> Bool {
        drop?.before == id
    }

    /// At the end, the last app that stays marks it.
    func isAfter(_ id: String) -> Bool {
        guard let drop, drop.before == nil else { return false }
        return order.last { !carried.contains($0) } == id
    }
}

/// The accent line between two rows where a drag would land.
private struct WorkshopInsertionMark: View {
    var body: some View {
        Capsule()
            .fill(Color.accentColor)
            .frame(height: 3)
            .padding(.horizontal, ThawSpacing.tight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
