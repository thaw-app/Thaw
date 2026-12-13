//
//  PunktoPanelLists.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The Visible and Hidden lists, one app per row or as icons, with the switch between the two.
extension PunktoPanel {
    var appList: some View {
        VStack(alignment: .leading, spacing: 0) {
            PanelListArea(scrollsByCount: listRowCount > Self.rowsBeforeScrolling, room: room, focusedApp: model.focusedApp) {
                lists
            }
            if model.reorderNeedsAccess {
                PanelActionRow(
                    title: "Grant Access to the Menu Bar Layout Table…",
                    subtitle: "Punkto needs this file to put apps in the order you drag them.",
                    action: narrowList
                ) {
                    PanelIcon(systemName: "lock.fill", color: .orange)
                }
                .padding(.top, ThawSpacing.hairline)
            } else if !model.listIsNarrowed {
                PanelActionRow(
                    title: "Show Only Apps with Menu Bar Items…",
                    subtitle: "Lists only apps with menu bar items, and keeps their order.",
                    action: narrowList
                ) {
                    PanelIcon(systemName: "line.3.horizontal.decrease", isActive: false)
                }
                .padding(.top, ThawSpacing.hairline)
            }
        }
    }

    /// Rows as the scroll threshold counts them: an app each, or a line of icons each.
    private var listRowCount: Int {
        switch appListLayout {
        case .list:
            model.visibleApps.count + model.hiddenApps.count
        case .icons:
            PanelIconMetrics.rows(model.visibleApps.count) + PanelIconMetrics.rows(model.hiddenApps.count)
        }
    }

    private var lists: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.compact) {
            PanelDropList(title: "Visible") {
                if model.visibleApps.isEmpty {
                    emptyList(model.apps.isEmpty ? "No apps found" : "Drag apps here to show their menu bar items.")
                }
                apps(model.visibleApps, hides: true)
            } drop: {
                model.dropAtEnd($0, hiding: false)
            }
            PanelDropList(title: "Hidden") {
                if model.hiddenApps.isEmpty {
                    emptyList("Drag apps here to hide their menu bar items.")
                }
                apps(model.hiddenApps, hides: false)
            } drop: {
                model.dropAtEnd($0, hiding: true)
            }
        }
        .overlay(alignment: .topTrailing) {
            layoutToggle
        }
        // A click on an empty spot clears the selection, as in Thaw's Layout.
        .contentShape(Rectangle())
        .onTapGesture {
            model.clearSelection()
        }
    }

    /// Shows the layout it switches to, at the end of the Visible header.
    private var layoutToggle: some View {
        let next: PunktoAppListLayout = appListLayout == .list ? .icons : .list
        let title = next == .icons ? String(localized: "Show as Icons", bundle: .module) : String(localized: "Show as List", bundle: .module)
        return Button {
            appListLayout = next
        } label: {
            Image(systemName: next == .icons ? "square.grid.3x3" : "list.bullet")
                .font(.callout)
                .foregroundStyle(ThawInk.supporting)
                .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .padding(.trailing, ThawSpacing.tight)
    }

    @ViewBuilder
    private func apps(_ apps: [HideableApp], hides: Bool) -> some View {
        switch appListLayout {
        case .list:
            ForEach(apps) { app in
                PanelAppRow(app: app, actions: actions(for: app, hides: hides))
                    .id(app.bundleID)
            }
        case .icons:
            if !apps.isEmpty {
                LazyVGrid(columns: PanelIconMetrics.columns, alignment: .leading, spacing: PanelIconMetrics.gap) {
                    ForEach(apps) { app in
                        PanelAppIcon(app: app, actions: actions(for: app, hides: hides))
                            .id(app.bundleID)
                    }
                }
                .padding(.horizontal, ThawSpacing.inset)
                .padding(.vertical, ThawSpacing.hairline)
            }
        }
    }

    private func actions(for app: HideableApp, hides: Bool) -> PanelAppActions {
        // Locked macOS items stay where they are, so a hide neither counts nor moves them.
        let moving = hides ? model.appsMoving(with: app).filter(model.canChoose) : model.appsMoving(with: app)
        let title = switch (hides, moving.count > 1) {
        case (true, true): String(localized: "Hide \(moving.count) Apps", bundle: .module)
        case (true, false): String(localized: "Hide", bundle: .module)
        case (false, true): String(localized: "Show \(moving.count) Apps", bundle: .module)
        case (false, false): String(localized: "Show", bundle: .module)
        }
        return PanelAppActions(
            isSelected: model.selection.contains(app.bundleID),
            isFocused: model.focusedApp == app.bundleID,
            moving: moving,
            moveTitle: title,
            lockReason: hides ? model.lockReason(for: app.bundleID) : nil,
            select: { model.select(app, kind: $0) },
            move: { model.setHidden(hides, for: moving) },
            // A Visible app's action hides, so a drop on it keeps the apps in that list, and the reverse.
            reorder: { model.drop($0, onto: app, hiding: !hides) },
            nudge: { model.nudge(app, by: $0) }
        )
    }

    private func emptyList(_ text: LocalizedStringKey) -> some View {
        Text(text, bundle: .module)
            .font(.callout)
            .foregroundStyle(ThawInk.supporting)
            .padding(.horizontal, ThawSpacing.inset)
            .padding(.vertical, ThawSpacing.tight)
    }

    private func narrowList() {
        Task { await model.narrowList() }
    }
}

/// The lists at their own height while the panel fits under Punkto's item, scrolling past that. Until the panel
/// is measured, or on a screen without room for more, they scroll past `rowsBeforeScrolling` apps at the default height.
struct PanelListArea<Lists: View>: View {
    let scrollsByCount: Bool
    let room: CGFloat?
    let focusedApp: String?
    @ViewBuilder let lists: Lists

    @State private var listsHeight: CGFloat?
    /// The panel's height outside the lists: everything above and below them.
    @State private var restHeight: CGFloat?

    var body: some View {
        let roomyHeight = PanelMetrics.roomyListHeight(room: room, rest: restHeight)
        let scrolls = if let roomyHeight, let listsHeight { listsHeight > roomyHeight } else { scrollsByCount }
        Group {
            if scrolls {
                ScrollViewReader { scroller in
                    ScrollView {
                        measuredLists
                    }
                    // The arrow keys can move past the visible part; the list follows them.
                    .onChange(of: focusedApp) { _, focused in
                        guard let focused else { return }
                        scroller.scrollTo(focused)
                    }
                }
                .frame(height: roomyHeight ?? PanelMetrics.listHeight)
            } else {
                measuredLists
            }
        }
        // One reading gives both heights, so the rest stays the same while the lists grow.
        .onGeometryChange(for: CGFloat?.self) { proxy in
            proxy.bounds(of: .named(PanelMetrics.panelSpace)).map { $0.height - proxy.size.height }
        } action: { rest in
            restHeight = rest
        }
    }

    private var measuredLists: some View {
        lists.onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
            listsHeight = height
        }
    }
}
