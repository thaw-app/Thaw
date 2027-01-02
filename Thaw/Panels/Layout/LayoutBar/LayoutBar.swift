//
//  LayoutBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

struct LayoutBar: View {
    private struct Representable: NSViewRepresentable {
        let appState: AppState
        let section: MenuBarSection.Name
        let selection: LayoutSelectionModel?
        let wrapsRows: Bool
        let isEditable: Bool

        func makeNSView(context _: Context) -> LayoutBarScrollView {
            let view = LayoutBarScrollView(appState: appState, section: section, selection: selection, wrapsRows: wrapsRows)
            view.isEditable = isEditable
            return view
        }

        func updateNSView(_ nsView: LayoutBarScrollView, context _: Context) {
            nsView.isEditable = isEditable
        }

        /// A bar that wraps is as tall as its rows at the offered width.
        func sizeThatFits(_ proposal: ProposedViewSize, nsView: LayoutBarScrollView, context _: Context) -> CGSize? {
            guard wrapsRows, let width = proposal.width, width.isFinite, width > 0 else { return nil }
            return CGSize(width: width, height: nsView.height(forWidth: width))
        }
    }

    /// Whether the bar draws its own surface.
    enum Chrome {
        /// Self-contained sampled-color card with a hairline and shadow, used in the full Layout pane.
        case card
        /// Host-supplied surface lets FoldedMenuBar stack scrolling bars in one container.
        case bare
    }

    @Environment(AppState.self) var appState

    let section: MenuBarSection.Name
    var chrome: Chrome = .card
    /// The pane's selection, shared by every section's bar.
    var selection: LayoutSelectionModel?
    /// Wraps the items onto as many rows as the width needs, instead of scrolling one row.
    var wrapsRows = false
    /// The section holds no items, so the bar says what a drop there does while it takes one.
    var isEmpty = false
    /// Under Native hiding only while the user edits.
    var isEditable = true

    private var backgroundShape: some InsettableShape {
        RoundedRectangle(cornerRadius: ThawRadius.card, style: .continuous)
    }

    var body: some View {
        switch chrome {
        case .card: card
        case .bare: bare
        }
    }

    @ViewBuilder private var bare: some View {
        if wrapsRows {
            mainContent
                .frame(maxWidth: .infinity)
        } else {
            mainContent
                .frame(height: LayoutBarScrollView.barHeight)
                .frame(maxWidth: .infinity)
        }
    }

    private var card: some View {
        bare
            .menuBarItemContainer(appState: appState)
            .containerShape(backgroundShape)
            .clipShape(backgroundShape)
            .contentShape([.interaction, .focusEffect], backgroundShape)
            .overlay {
                backgroundShape
                    .strokeBorder(.separator.opacity(0.5), lineWidth: 0.5)
            }
            // Match ThawGlass card depth without glass material over the sampled menu bar color.
            .thawShadow(.raised)
    }

    private var mainContent: some View {
        // Concealed items may lack captures; keep placeholders draggable rather than hiding the interactive bar.
        Representable(appState: appState, section: section, selection: selection, wrapsRows: wrapsRows, isEditable: isEditable)
            .overlay {
                if isEmpty, isEditable {
                    LayoutSectionInvitation(section: section)
                }
            }
    }
}
