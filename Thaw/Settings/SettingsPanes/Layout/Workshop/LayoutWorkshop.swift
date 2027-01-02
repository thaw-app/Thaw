//
//  LayoutWorkshop.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// Layout's editor on the settings page while the hidden enableLayoutWorkshop flag is on: one menu bar over the
/// desktop, in one of two models. Sections draws every section on the bar over a library of every app; the Pocket draws each app
/// once, the Visible ones on the bar and the hidden ones in a tray hanging from it.
struct LayoutWorkshopSection: View {
    @Environment(AppState.self) private var appState
    let itemManager: MenuBarItemManager
    @State private var model: WorkshopModel?

    var body: some View {
        // As the cards do: a header, so no row clips the editor and no card draws behind it.
        Section { /* No rows: the editor is the header. */ } header: {
            Group {
                if let model {
                    LayoutWorkshop(model: model)
                } else {
                    Color.clear.frame(height: WorkshopStage.height)
                }
            }
            .textCase(nil)
            .font(ThawType.body)
            .foregroundStyle(.primary)
            .containerRelativeFrame(.horizontal) { width, _ in FormCardWidth.inColumn(width) }.frame(minWidth: 0, maxWidth: .infinity)
            .layoutBarsLoading(itemManager: itemManager)
            .onAppear {
                let model = model ?? WorkshopModel(environment: .live(appState: appState))
                self.model = model
                model.start()
            }
            .onDisappear { model?.stop() }
        } footer: {
            HiddenItemCaptureFooter(text: Text(Self.hint(for: model?.style ?? .current)), searchAnchor: "layout.captureHiddenItems") {
                LayoutPopOutButton(purpose: .arrangement)
                    .labelStyle(.titleOnly)
            }
        }
        LayoutRefusalNotice()
    }

    private static func hint(for style: WorkshopStyle) -> LocalizedStringKey {
        switch style {
        case .sections:
            "Drag an app along the menu bar to move it, down off the bar to hide it, or from below onto the bar to show it. Click \(Constants.displayName)’s icon in the picture to see your hidden apps."
        case .pocket:
            "Drag an app up onto the menu bar to show it, or down into the tray under it to hide it."
        }
    }
}

/// Where drags are measured, so the stage and the library agree on where the pointer is.
nonisolated enum WorkshopSpace {
    static let name = "LayoutWorkshop"
}

/// Where the keyboard is in the workshop.
enum WorkshopFocus: Hashable {
    case library
    case strip
    /// The Pocket's bar, the only place its Visible apps are.
    case bar
    /// The Pocket's tray under the bar.
    case tray
    /// One of the Pocket's lists.
    case collection(MenuBarSectionName)
}

/// The switch between the two models, then the stage, and under it the strip and the library, or the Pocket's
/// filter, toolbar and lists.
struct LayoutWorkshop: View {
    let model: WorkshopModel
    @FocusState private var focus: WorkshopFocus?

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.inset) {
            WorkshopStylePicker(model: model)
            WorkshopStage(model: model, focus: $focus)
            switch model.style {
            case .sections:
                Group {
                    WorkshopStripView(model: model, focus: $focus)
                    WorkshopLibraryView(model: model, focus: $focus)
                        .padding(.top, ThawSpacing.tight)
                }
                .transition(.opacity)
            case .pocket:
                WorkshopPocketView(model: model, focus: $focus)
                    .transition(.opacity)
            }
        }
        .coordinateSpace(.named(WorkshopSpace.name))
        .overlay(alignment: .topLeading) {
            if let drag = model.drag, let app = drag.apps.first {
                WorkshopGhost(picture: model.environment.source.picture(app.item, nil), count: drag.apps.count)
                    .position(drag.location)
                    .allowsHitTesting(false)
            }
        }
    }
}

/// The icon a drag carries, lifted on a chip of glass so it reads over the bar and the desktop alike, with a count
/// when it carries several.
private struct WorkshopGhost: View {
    private static let cell: CGFloat = 32
    /// Room around the chip for its shadow.
    private static let margin: CGFloat = 12

    let picture: AnyView
    let count: Int

    var body: some View {
        picture
            .frame(height: PanelMetrics.chip)
            .frame(width: Self.cell, height: Self.cell)
            .thawGlass(.panel, in: RoundedRectangle(cornerRadius: ThawRadius.control, style: .continuous))
            .shadow(color: .black.opacity(0.22), radius: 6, y: 3)
            .frame(width: Self.cell + 2 * Self.margin, height: Self.cell + 2 * Self.margin)
            .accessibilityHidden(true)
            .overlay(alignment: .topTrailing) {
                if count > 1 {
                    Text(count, format: .number)
                        .font(ThawType.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, ThawSpacing.compact)
                        .background(Color.accentColor, in: Capsule())
                        .padding(ThawSpacing.compact)
                }
            }
    }
}
