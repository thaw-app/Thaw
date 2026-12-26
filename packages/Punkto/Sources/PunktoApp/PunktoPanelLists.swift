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
            if hasListTools {
                listTools
                    .padding(.top, ThawSpacing.hairline)
            }
        }
    }

    /// Whether the lists can still be narrowed to the apps with menu bar items, or need a file to keep their order.
    var hasListTools: Bool {
        model.reorderNeedsAccess || !model.listIsNarrowed
    }

    @ViewBuilder
    var listTools: some View {
        if model.reorderNeedsAccess {
            PanelActionRow(
                title: "Grant Access to the Menu Bar Layout Table…",
                subtitle: "Punkto needs this file to put apps in the order you drag them.",
                action: narrowList
            ) {
                PanelIcon(systemName: "lock.fill", color: .orange)
            }
        } else if !model.listIsNarrowed {
            PanelActionRow(
                title: "Show Only Apps with Menu Bar Items…",
                subtitle: "Lists only apps with menu bar items, and keeps their order.",
                action: narrowList
            ) {
                PanelIcon(systemName: "line.3.horizontal.decrease", isActive: false)
            }
        }
    }

    /// The pin, beside the list switch or on a page's title.
    var pinToggle: some View {
        PanelPinToggle(isPinned: pinBinding, words: .punkto)
    }

    var pinBinding: Binding<Bool> {
        Binding(get: { isPinned }, set: { pinned in
            isPinned = pinned
            pinChanged(pinned)
        })
    }

    /// A sidebar's icons sit in Thaw's larger sidebar cells.
    private var iconGrid: PanelIconGrid {
        PanelIconGrid.placed(placement)
    }

    /// Rows as the scroll threshold counts them: an app each, or a line of icons each.
    private var listRowCount: Int {
        switch appListLayout {
        case .list:
            model.visibleApps.count + model.hiddenApps.count
        case .icons:
            iconGrid.rows(model.visibleApps.count) + iconGrid.rows(model.hiddenApps.count)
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
            HStack(spacing: 0) {
                PanelLayoutToggle(layout: $appListLayout, words: .punkto)
                pinToggle
            }
        }
        // A click on an empty spot clears the selection, as in Thaw's Layout.
        .contentShape(Rectangle())
        .onTapGesture {
            model.clearSelection()
        }
    }

    @ViewBuilder
    func apps(_ apps: [HideableApp], hides: Bool) -> some View {
        switch appListLayout {
        case .list:
            ForEach(apps) { app in
                PanelAppRow(app: app, actions: actions(for: app, hides: hides))
                    .id(app.bundleID)
            }
        case .icons:
            if !apps.isEmpty {
                PanelIconGridView(grid: iconGrid, spans: apps.map { _ in 1 }) {
                    ForEach(apps) { app in
                        PanelAppIcon(app: app, actions: actions(for: app, hides: hides), grid: iconGrid)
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
            badge: badge(app.bundleID),
            select: { model.select(app, kind: $0) },
            move: { model.setHidden(hides, for: moving) },
            // A Visible app's action hides, so a drop on it keeps the apps in that list, and the reverse.
            reorder: { model.drop($0, onto: app, hiding: !hides) },
            nudge: { model.nudge(app, by: $0) }
        )
    }

    func emptyList(_ text: LocalizedStringKey) -> some View {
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
