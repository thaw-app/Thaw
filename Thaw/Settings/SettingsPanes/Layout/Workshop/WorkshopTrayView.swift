//
//  WorkshopTrayView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// The Pocket's tray, hanging from the stage's bar in the bar's material and ink: the hidden apps' pictures in rows,
/// Always Hidden folded under a hairline while that section is on, and a line naming the app under the pointer or the
/// one last chosen. Its apps are chosen, dragged and moved as the bar's are, and take the keyboard as one run.
struct WorkshopTrayView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.thawTextSize) private var textSize
    let model: WorkshopModel
    /// The bar's ink, which the tray draws its pictures and words in.
    let ink: ColorScheme
    var focus: FocusState<WorkshopFocus?>.Binding

    var body: some View {
        let tray = model.tray
        // Square where it meets the bar and rounded below, so it hangs from the bar.
        let shape = UnevenRoundedRectangle(bottomLeadingRadius: ThawRadius.card, bottomTrailingRadius: ThawRadius.card, style: .continuous)
        ZStack(alignment: .topLeading) {
            ForEach(tray.zones, id: \.section) { zone in
                WorkshopTrayZone(model: model, tray: tray, zone: zone)
            }
            apps(in: tray)
            nameLine(of: tray)
        }
        .environment(\.colorScheme, ink)
        .frame(width: tray.size.width, height: tray.size.height, alignment: .topLeading)
        .background { Color.clear.menuBarItemContainer(appState: appState) }
        .clipShape(shape)
        .contentShape(shape)
        .onTapGesture { model.selection.clear() }
        .focusable(interactions: .edit)
        .focusEffectDisabled()
        .focused(focus, equals: .tray)
        .modifier(WorkshopKeys(model: model, order: tray.order, columns: 1, focus: focus, vertical: tray.neighbour))
        .onChange(of: textSize, initial: true) { model.textSize = textSize }
        .accessibilityElement(children: .contain)
    }

    private func apps(in tray: WorkshopTray) -> some View {
        let apps = Dictionary(model.content.apps.map { ($0.id, $0) }) { first, _ in first }
        let shown = model.pocketOrder
        let finds = model.finds
        return ForEach(tray.entries) { entry in
            if let app = apps[entry.id] {
                let isFound = finds.map { $0.contains(app.id) }
                WorkshopAppPicture(
                    model: model,
                    app: app,
                    width: entry.frame.width,
                    opacity: WorkshopBar.opacity(width: entry.frame.width, isFound: isFound),
                    isLit: isFound == true,
                    isLead: focus.wrappedValue == .tray && model.selection.lead == app.id
                )
                .modifier(WorkshopAppInteractions(model: model, app: app, section: entry.section, apps: shown, place: .tray, focus: focus, namesItself: false))
                .offset(x: entry.frame.minX, y: entry.frame.minY)
            }
        }
    }

    /// Kept at the foot whether it names an app or not, so the tray never changes height for it. VoiceOver reads each
    /// app's name on the app itself.
    private func nameLine(of tray: WorkshopTray) -> some View {
        let name = tray.named(pointer: model.pointer?.app, lead: model.selection.lead).flatMap(model.app)?.name
        return Text(verbatim: name ?? "")
            .font(ThawType.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, WorkshopTray.padding)
            .frame(width: tray.size.width, height: tray.nameLine.height, alignment: .leading)
            .offset(y: tray.nameLine.minY)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// What a hidden section's part of the tray draws behind its apps: after the first, a hairline and the folded row
/// over it, and where to drag apps while it holds none.
private struct WorkshopTrayZone: View {
    let model: WorkshopModel
    let tray: WorkshopTray
    let zone: WorkshopTray.Zone

    var body: some View {
        let width = tray.size.width
        if let fold = zone.fold {
            Rectangle()
                .fill(Color.primary.opacity(0.1))
                .frame(width: max(width - 2 * ThawSpacing.inset, 0), height: WorkshopTray.separator)
                .offset(x: ThawSpacing.inset, y: zone.frame.minY)
                .accessibilityHidden(true)
            WorkshopFoldRow(model: model, isCompact: true)
                .padding(.horizontal, WorkshopTray.padding)
                .frame(width: width, height: fold.height)
                .background {
                    // Folded, the row is where a drag lands in Always Hidden, so it marks itself while one is over it.
                    if zone.rows.isEmpty, model.pocketDrop(in: zone.section) != nil {
                        WorkshopDropMark(isTargeted: true)
                            .padding(.horizontal, ThawSpacing.tight)
                    }
                }
                .offset(y: fold.minY)
        }
        if zone.isEmpty, let row = zone.rows.first {
            Text("Drag apps here")
                .font(ThawType.caption)
                .foregroundStyle(.secondary)
                .frame(width: width, height: tray.metrics.rowHeight)
                .offset(y: row.minY)
                .allowsHitTesting(false)
        }
    }
}
