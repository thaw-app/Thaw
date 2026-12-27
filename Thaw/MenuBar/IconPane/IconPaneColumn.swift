//
//  IconPaneColumn.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// The pane as a sidebar: a card each for the search field, the notices, the hidden apps with a badge, every section and the tools, with the app's
/// bar under the last card. A click between the cards clears the selection and leaves the pane open.
struct IconPaneColumn: View {
    let rows: IconPaneRows
    /// Opens a folded card once a drag has rested on it for a moment.
    @State private var spring: Task<Void, Never>?

    /// How long a drag rests on a folded card before it opens.
    static let springDelay: Duration = .milliseconds(500)

    private var state: IconPaneState {
        rows.state
    }

    var body: some View {
        let content = state.shown
        PanelColumn(room: state.room, focusID: Self.scrollID(of: state.focus)) {
            PanelCard {
                // The field shakes inside its card: the window's clear room beside the cards is narrower than the
                // shake, so a shaking card would be cut off at the window's edge.
                rows.searchField
                    .modifier(RefusalShake(refusal: state.returnRefusal))
            }
            .modifier(IconPaneSearchRefusal(refusal: state.returnRefusal))
            if rows.hasNotices(content) {
                PanelCard {
                    rows.notices(content, divided: false)
                }
            }
            if !content.appsNeedingAttention.isEmpty {
                attentionCard(content)
            }
            if content.apps.isEmpty, !state.query.isEmpty {
                PanelCard {
                    IconPaneAppList.note("No apps match")
                }
            } else {
                ForEach(content.sections, id: \.self) { section in
                    sectionCard(section, content: content)
                }
            }
            if rows.hasTools(content) {
                PanelCard {
                    rows.tools(content)
                }
            }
        } bar: {
            IconPaneBar(state: state, run: rows.run, updateAvailable: content.updateAvailable)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            state.clearSelection()
        }
    }

    /// The hidden apps with a badge, each with what its badge says. A click opens the app's item.
    private func attentionCard(_ content: IconPaneContent) -> some View {
        let title = Text("Needs Attention", comment: "The card in the Thaw icon's sidebar that lists the hidden apps with a badge on their Dock icon.")
        return PanelCard(title: title) {
            PanelCardHeader(title: title) {
                Image(systemName: "bell.badge")
            } trailing: {
                EmptyView()
            }
        } rows: {
            ForEach(content.appsNeedingAttention) { app in
                PanelActionRow(
                    title: Text(verbatim: app.name),
                    accessory: content.badges[app.id].map { Text(verbatim: $0) },
                    isFocused: state.focus == .attention(app.id),
                    action: { rows.run(.openItem(app.item)) },
                    leading: { rows.source.picture(app.item, nil).frame(height: PanelMetrics.chip).accessibilityHidden(true) }
                )
                .id(IconPaneTarget.attention(app.id))
            }
        }
    }

    private func fold(_ card: IconPaneCard) -> PanelFold {
        let isFolded = state.folds.isFolded(card)
        return PanelFold(isFolded: isFolded, label: Text(verbatim: card.spokenName(isFolded: isFolded))) {
            rows.run(.fold(card))
        }
    }

    /// The view ID the column scrolls to for the keyboard's row: an app's row, or the card a switch sits on.
    static func scrollID(of focus: IconPaneTarget?) -> AnyHashable? {
        switch focus {
        case let .app(id)?: id
        case let .section(name)?: IconPaneTarget.card(IconPaneCard(name))
        case let focus?: focus
        case nil: nil
        }
    }

    /// A section's apps under its name and how many there are. Hidden and Always Hidden carry their show switch. The
    /// whole card, folded or not, takes apps dropped on it; an empty one is its header alone until a drag opens a
    /// place to drop.
    private func sectionCard(_ section: MenuBarSectionName, content: IconPaneContent) -> some View {
        let card = IconPaneCard(section)
        let count = content.apps(in: section).count
        let folding = fold(card)
        return PanelCard(title: Text(section.localized), fold: folding) {
            PanelCardHeader(title: Text(section.localized), count: count, countLabel: Text("\(count) apps"), isFocused: state.focus == .card(card), fold: folding) {
                Image(systemName: card.systemImage)
            } trailing: {
                if let toggle = content.sectionToggles.first(where: { $0.name == section }) {
                    sectionSwitch(toggle)
                }
            }
            .id(IconPaneTarget.card(card))
        } rows: {
            if count > 0 {
                IconPaneSectionApps(source: rows.source, state: state, run: rows.run, section: section)
                    .padding(.bottom, ThawSpacing.tight)
            } else if state.isDragging {
                PanelDropArea()
            }
        }
        .modifier(PanelDropTarget(shape: PanelMetrics.cardShape, isLit: state.takesDrag(in: section), targeted: { springOpen(card, isOver: $0) }, drop: {
            IconPaneSectionApps.drop(IconPaneArrange.drop($0, before: nil, in: section, content: content), run: rows.run)
        }))
    }

    /// Opens card once a drag has rested on it for springDelay, if it's folded. A drag that moves on first leaves it
    /// folded.
    private func springOpen(_ card: IconPaneCard, isOver: Bool) {
        spring?.cancel()
        guard isOver, state.folds.isFolded(card) else { return }
        spring = Task {
            try? await Task.sleep(for: Self.springDelay)
            guard !Task.isCancelled else { return }
            rows.run(.holdOpen(card))
        }
    }

    /// Shows the section's items while on, in place of the Show and Hide rows under the icon. Its help has the shortcut.
    private func sectionSwitch(_ toggle: IconPaneContent.SectionToggle) -> some View {
        let title = IconPaneContent.sectionToggleTitle(isHidden: true, name: toggle.name)
        return Toggle(isOn: Binding(get: { !toggle.isHidden }, set: { _ in rows.run(.toggleSection(toggle.name)) })) {
            Text(verbatim: title)
        }
        .toggleStyle(.switch)
        .labelsHidden()
        .controlSize(.small)
        .disabled(!toggle.isEnabled)
        .help(Text(verbatim: [title, toggle.shortcut].compactMap(\.self).joined(separator: " ")))
        .padding(ThawSpacing.hairline)
        .background(RowHighlight(isFocused: state.focus == .section(toggle.name), horizontalInset: 0))
    }
}
