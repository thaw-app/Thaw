//
//  PunktoPanelColumn.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// A sidebar card that folds: one per list. The raw values are stored settings: don't rename them.
nonisolated enum PunktoPanelCard: String, CaseIterable, Hashable {
    case visible
    case hidden

    var systemImage: String {
        switch self {
        case .visible: "eye"
        case .hidden: "eye.slash"
        }
    }

    var name: String {
        switch self {
        case .visible: String(localized: "Visible", bundle: .module)
        case .hidden: String(localized: "Hidden", bundle: .module)
        }
    }

    func spokenName(isFolded: Bool) -> String {
        isFolded
            ? String(localized: "\(name), collapsed", bundle: .module, comment: "VoiceOver name of a folded card in the panel's sidebar.")
            : String(localized: "\(name), expanded", bundle: .module, comment: "VoiceOver name of an open card in the panel's sidebar.")
    }
}

extension PunktoModel {
    /// The lists the arrow keys move through, Visible then Hidden. A list the sidebar has folded counts as empty.
    func keyboardLists(skipping folded: Set<PunktoPanelCard> = []) -> [[HideableApp]] {
        [folded.contains(.visible) ? [] : visibleApps, folded.contains(.hidden) ? [] : hiddenApps]
    }

    /// A sidebar card is folded: its apps leave the selection, and the keyboard with them.
    func cardFolded(_ card: PunktoPanelCard) {
        selection.retain([], in: card == .hidden ? .hidden : .visible)
        if (card == .hidden ? hiddenApps : visibleApps).contains(where: { $0.bundleID == focusedApp }) {
            focusedApp = nil
        }
    }
}

/// The panel as a sidebar, laid out as Thaw's icon pane is: a card each for the notices, the two lists and the
/// list's tools, with Punkto's bar under the last card. A page takes the cards' place in a card of its own.
extension PunktoPanel {
    var column: some View {
        PanelColumn(room: room, focusID: model.focusedApp.map { AnyHashable($0) }) {
            if let page = navigation.page {
                PanelCard {
                    PanelBackRow(title: page.title) { navigation.page = nil }
                    PanelDivider()
                    view(for: page)
                }
            } else {
                if hasNotices {
                    PanelCard {
                        notices(divided: false)
                    }
                }
                if showsApps {
                    listCard(.visible)
                    listCard(.hidden)
                    if hasListTools {
                        PanelCard {
                            listTools
                        }
                    }
                }
            }
        } bar: {
            bar
        }
        // A click between the cards clears the selection, as in Thaw's sidebar.
        .contentShape(Rectangle())
        .onTapGesture {
            model.clearSelection()
        }
        // Apps also end up in a folded card when they move there, or when the panel turns into a sidebar.
        .onChange(of: model.hidden, initial: true) {
            for card in PunktoPanelCard.allCases where folds.isFolded(card) {
                model.cardFolded(card)
            }
        }
    }

    /// A list's apps under its name and how many there are. The whole card, folded or not, takes apps dropped on it.
    private func listCard(_ card: PunktoPanelCard) -> some View {
        let listed = card == .hidden ? model.hiddenApps : model.visibleApps
        let folding = fold(card)
        let title = Text(verbatim: card.name)
        return PanelCard(title: title, fold: folding) {
            PanelCardHeader(title: title, count: listed.count, countLabel: Text("\(listed.count) Apps", bundle: .module), fold: folding) {
                Image(systemName: card.systemImage)
            } trailing: {
                EmptyView()
            }
        } rows: {
            if listed.isEmpty {
                emptyList(emptyText(for: card))
            } else {
                apps(listed, hides: card == .visible)
                    .padding(.bottom, ThawSpacing.tight)
            }
        }
        .modifier(PanelDropTarget(shape: PanelMetrics.cardShape, drop: { model.dropAtEnd($0, hiding: card == .hidden) }))
    }

    private func emptyText(for card: PunktoPanelCard) -> LocalizedStringKey {
        switch card {
        case .visible: model.apps.isEmpty ? "No apps found" : "Drag apps here to show their menu bar items."
        case .hidden: "Drag apps here to hide their menu bar items."
        }
    }

    private func fold(_ card: PunktoPanelCard) -> PanelFold {
        let isFolded = folds.isFolded(card)
        return PanelFold(isFolded: isFolded, label: Text(verbatim: card.spokenName(isFolded: isFolded))) {
            settle()
            withThawAnimation(ThawMotion.settle) {
                folds.toggle(card)
            }
            UserDefaults.standard.set(folds.stored, forKey: PunktoSettings.panelFoldedCardsKey)
            if folds.isFolded(card) {
                model.cardFolded(card)
            }
        }
    }
}

/// The bar under the sidebar's cards: Punkto's icon and name, then the list switch, Settings, More and the pin.
/// While apps are selected it acts on them instead.
extension PunktoPanel {
    private var bar: some View {
        let selected = navigation.page == nil ? model.selection.itemIDs.values.flatMap(\.self).sorted() : []
        return ZStack {
            if selected.isEmpty {
                appBar
                    .transition(.opacity)
            } else {
                selectionBar(selected)
                    .transition(.opacity)
            }
        }
        .padding(.leading, ThawSpacing.inset)
        .padding(.trailing, ThawSpacing.compact)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .thawAnimation(ThawMotion.quick, value: selected.isEmpty)
    }

    private var appBar: some View {
        HStack(spacing: ThawSpacing.hairline) {
            HStack(spacing: ThawSpacing.base) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: barIcon, height: barIcon)
                    .accessibilityHidden(true)
                Text(verbatim: PunktoAccessGuide.appName)
                    .font(ThawType.label)
                    .lineLimit(1)
            }
            Spacer(minLength: ThawSpacing.base)
            PanelLayoutToggle(layout: $appListLayout, words: .punkto, place: .bar)
            barButton("gearshape", title: Text("Settings", bundle: .module)) {
                navigation.page = navigation.page == .settings ? nil : .settings
            }
            barButton("ellipsis", title: Text("More", bundle: .module), action: showMore)
                .background(PanelMenuAnchor { moreAnchor.view = $0 })
            PanelPinToggle(isPinned: pinBinding, words: .punkto, place: .bar)
        }
    }

    private func selectionBar(_ selected: [String]) -> some View {
        let hidden = selected.filter(model.hidden.contains)
        let hideable = selected.filter { !model.hidden.contains($0) && model.canChoose($0) }
        return HStack(spacing: ThawSpacing.hairline) {
            Text("\(selected.count) apps selected", bundle: .module)
                .font(ThawType.label)
                .lineLimit(1)
            Spacer(minLength: ThawSpacing.base)
            if !hidden.isEmpty {
                barButton(PunktoPanelCard.visible.systemImage, title: Text(verbatim: PunktoPanelCard.visible.name)) {
                    model.setHidden(false, for: hidden)
                }
            }
            if !hideable.isEmpty {
                barButton(PunktoPanelCard.hidden.systemImage, title: Text(verbatim: PunktoPanelCard.hidden.name)) {
                    model.setHidden(true, for: hideable)
                }
            }
            barButton("xmark", title: Text("Deselect All", bundle: .module), action: model.clearSelection)
        }
    }

    private func barButton(_ systemName: String, title: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.callout)
                .foregroundStyle(ThawInk.supporting)
                .frame(width: PanelMetrics.chip, height: PanelMetrics.chip)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .modifier(PanelToolChrome(place: .bar))
    }

    /// What the sidebar leaves out of its bar: the other pages, About and Quit. It opens once the click that asked
    /// for it has been handled, since a menu holds the main thread while it's open.
    private func showMore() {
        let menu = NSMenu()
        for page in [PunktoPanelPage.privacy, .automation] {
            menu.addItem(ClosureMenuItem(title: page.name) { navigation.page = page })
        }
        menu.addItem(.separator())
        menu.addItem(ClosureMenuItem(title: String(localized: "About Punkto", bundle: .module)) { about() })
        menu.addItem(ClosureMenuItem(title: String(localized: "Quit Punkto", bundle: .module)) { quit() })
        Task {
            guard let anchor = moreAnchor.view, anchor.window != nil else { return }
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.maxY + ThawSpacing.tight), in: anchor)
        }
    }
}
