//
//  WorkshopLibraryView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// Every app as an icon with its name under it, filtered by section and by name, chosen and dragged as in Finder.
struct WorkshopLibraryView: View {
    @Bindable var model: WorkshopModel
    var focus: FocusState<WorkshopFocus?>.Binding

    var body: some View {
        let apps = model.libraryApps
        let counts = model.filterCounts
        VStack(alignment: .leading, spacing: ThawSpacing.inset) {
            HStack(alignment: .center, spacing: ThawSpacing.inset) {
                Text("Menu Bar Items")
                    .font(ThawType.heading)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: ThawSpacing.base)
                ThawPicker("Sort By", selection: $model.sort) {
                    Text("Name").tag(WorkshopSort.name)
                    Text("Menu Bar Order").tag(WorkshopSort.position)
                }
                .help("Sort the apps by name or by where they sit in the menu bar")
                SettingsFilterField(prompt: "Filter items", clearLabel: "Clear filter", text: $model.query)
                    .frame(maxWidth: 200)
            }
            ThawPillPicker(
                selection: $model.filter,
                options: WorkshopFilter.offered(for: model.content.sections).map { filter in
                    ThawSegment(filter, title: Self.title(of: filter, count: counts[filter] ?? 0))
                }
            )
            grid(apps)
        }
        .onChange(of: apps.map(\.id)) { _, ids in
            model.selection.keep(only: Set(ids))
        }
        .modifier(WorkshopRightClicks(model: model))
    }

    private func grid(_ apps: [IconPaneApp]) -> some View {
        let sections = model.shownSections
        let order = apps.map(\.id)
        let columns = Array(
            repeating: GridItem(.fixed(WorkshopLibrary.cell), spacing: WorkshopLibrary.columnSpacing, alignment: .top),
            count: model.columns
        )
        return LazyVGrid(columns: columns, alignment: .leading, spacing: WorkshopLibrary.rowSpacing) {
            ForEach(apps) { app in
                let section = sections[app.id] ?? app.section
                WorkshopAppCell(
                    model: model,
                    app: app,
                    section: section,
                    isLead: focus.wrappedValue == .library && model.selection.lead == app.id,
                    isCarried: model.drag?.ids.contains(app.id) == true && model.drag?.origin == .library
                )
                .modifier(WorkshopAppInteractions(model: model, app: app, section: section, apps: apps, place: .library, focus: focus))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            if apps.isEmpty {
                Text("No apps match")
                    .font(ThawType.detail)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: apps.isEmpty ? WorkshopLibrary.cell : 0)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { model.columns = WorkshopLibrary.columns(fitting: $0) }
        .contentShape(Rectangle())
        .onTapGesture { model.selection.clear() }
        .focusable(interactions: .edit)
        .focusEffectDisabled()
        .focused(focus, equals: .library)
        .modifier(WorkshopKeys(model: model, order: order, columns: model.columns, focus: focus))
    }

    /// A pill's name with how many apps it shows, as one string so a language can put the count where it reads best.
    static func title(of filter: WorkshopFilter, count: Int) -> LocalizedStringResource {
        switch filter {
        case .all: "All \(count)"
        case .visible: "Visible \(count)"
        case .hidden: "Hidden \(count)"
        case .alwaysHidden: "Always Hidden \(count)"
        }
    }
}

/// An app's own icon where it has one, and the item's picture for macOS's and Thaw's own items.
struct WorkshopAppIcon: View {
    let app: IconPaneApp
    let length: CGFloat

    var body: some View {
        Group {
            if !app.item.tag.isSystemItem, OverflowFallbackIcon.itemIcon(for: app.item) != nil {
                MenuBarItemSourceIcon(item: app.item, length: length)
            } else {
                MenuBarItemRowImage(item: app.item, columnWidth: length)
            }
        }
        .frame(width: length, height: length)
        .accessibilityHidden(true)
    }
}
