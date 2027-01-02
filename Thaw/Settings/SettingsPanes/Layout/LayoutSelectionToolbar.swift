//
//  LayoutSelectionToolbar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// Acts on several selected items above the Layout bars, in the hint's room so nothing moves as it comes and goes.
struct LayoutSelectionToolbar: View {
    @Environment(AppState.self) private var appState
    let selection: LayoutSelectionModel

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            Text("\(selection.count) items selected")
                .font(ThawType.label)
            Spacer(minLength: ThawSpacing.base)
            ForEach(LayoutSelectionActions(selection: selection, appState: appState).moveTargets(), id: \.self) { target in
                Button(Self.title(of: target)) {
                    LayoutItemVisibility.moveSelection(to: target, selection: selection, appState: appState)
                }
                .buttonStyle(.settingsGlass)
            }
            if let grouping = LayoutSelectionGrouping.make(selection: selection, appState: appState), grouping.canGroup {
                Button("Group") {
                    grouping.group()
                }
                .buttonStyle(.settingsGlass)
            }
            Button {
                selection.clear()
            } label: {
                Label("Deselect All", systemImage: "xmark")
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.settingsGlass)
            .help("Deselect All")
        }
    }

    /// What moving the selected items to section is called.
    static func title(of section: MenuBarSectionName) -> LocalizedStringResource {
        switch section {
        case .visible: "Show"
        case .hidden: "Hide"
        case .alwaysHidden:
            LocalizedStringResource(
                "Move to Always Hidden",
                comment: "Button in the toolbar under the Layout bars: moves the selected items to Always Hidden."
            )
        }
    }
}

/// Swaps a row for the selection's toolbar while several items are selected, in a row as tall as the taller of
/// the two.
struct LayoutSelectionToolbarSwap: ViewModifier {
    let selection: LayoutSelectionModel
    var isEnabled = true

    func body(content: Content) -> some View {
        let isShown = selection.count > 1
        ZStack(alignment: .leading) {
            content
                .opacity(isShown ? 0 : 1)
                .allowsHitTesting(!isShown)
                .accessibilityHidden(isShown)
                .disabled(isShown)
            LayoutSelectionToolbar(selection: selection)
                .opacity(isShown ? 1 : 0)
                .allowsHitTesting(isShown)
                .accessibilityHidden(!isShown)
                .disabled(!isShown || !isEnabled)
        }
        .thawAnimation(ThawMotion.quick, value: isShown, reduced: .fade)
    }
}

extension View {
    func layoutSelectionToolbar(_ selection: LayoutSelectionModel, isEnabled: Bool = true) -> some View {
        modifier(LayoutSelectionToolbarSwap(selection: selection, isEnabled: isEnabled))
    }
}
