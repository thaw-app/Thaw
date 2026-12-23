//
//  MenuBarSearchList.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// The results in ThawUI's launcher list. The keys stay with the panel; a
/// click selects, a double click opens and a right click shows the actions.
/// A click doesn't open, as it does in the icon pane: the list's double-click
/// gesture holds back any tap in a row, the row's own too, until no second
/// click can come.
struct MenuBarSearchList: View {
    @Environment(\.menuBarSearchPanel) private var panel
    @Environment(MenuBarSearchModel.self) private var model

    var body: some View {
        let results = model.results
        LauncherResultList(
            rows: results,
            selection: model.selectedIndex ?? -1,
            section: \.section,
            select: { model.selection = results[$0].id },
            activate: { panel?.activate(results[$0].item) },
            rowContent: { result, selected in
                MenuBarSearchRow(result: result, selected: selected)
            }
        )
    }
}

/// One item as a Floe palette row: picture, name, owning app, and the item's
/// section where no heading names it. A rename puts a field in the name's
/// place. A right click opens the actions menu ⌘K opens.
private struct MenuBarSearchRow: View {
    @Environment(\.menuBarSearchPanel) private var panel
    @Environment(MenuBarSearchModel.self) private var model
    /// Grows with the text size, as the row's text does.
    @ThawScaledMetric private var rowHeight = PanelRow.height

    let result: MenuBarSearchResult
    let selected: Bool

    var body: some View {
        let item = result.item
        let name = MenuBarItemDisplayName.displayName(for: item)
        let isRenaming = model.renameSession?.targets(item) == true
        // PaletteRow's measures, with an image slot that widens for an item
        // as wide as the clock instead of squeezing it into a square.
        HStack(spacing: PanelRow.iconSpacing) {
            MenuBarItemRowImage(item: item)
            if isRenaming {
                MenuBarItemRenameField(item: item)
                    .font(ThawType.body)
            } else {
                Text(name)
                    .font(ThawType.body)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if !isRenaming {
                details(ownerName: result.ownerName == name ? nil : result.ownerName, section: result.sectionLabel)
            }
        }
        .padding(.horizontal, PanelRow.inset)
        .frame(minHeight: rowHeight)
        .modifier(SearchRowBackground(selected: selected))
        .background {
            MenuBarSearchRowMenu {
                guard let menu = panel?.itemActionsMenu(for: result.id) else { return nil }
                // The menu acts on this row, so the highlight goes to it, as a right click selects in Finder.
                model.selection = result.id
                return menu
            }
        }
        .accessibilityElement(children: isRenaming ? .contain : .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func details(ownerName: String?, section: String?) -> some View {
        HStack(spacing: ThawSpacing.tight) {
            if let ownerName {
                Text(verbatim: ownerName)
                    .lineLimit(1)
            }
            if ownerName != nil, section != nil {
                Text(verbatim: "·")
                    .accessibilityHidden(true)
            }
            if let section {
                Text(verbatim: section)
                    .fixedSize()
            }
        }
        .font(ThawType.caption)
        .foregroundStyle(.secondary)
    }
}

/// The AppKit view behind a row that takes its right click and Control-click, the menus SwiftUI can't host.
private struct MenuBarSearchRowMenu: NSViewRepresentable {
    let makeMenu: @MainActor () -> NSMenu?

    func makeNSView(context _: Context) -> LayoutItemListMenuHost.MenuView {
        let view = LayoutItemListMenuHost.MenuView()
        view.makeMenu = makeMenu
        return view
    }

    func updateNSView(_ view: LayoutItemListMenuHost.MenuView, context _: Context) {
        view.makeMenu = makeMenu
    }
}

// MARK: - Rename field

/// The field a row shows in place of its name while renaming: Return saves, Escape cancels.
private struct MenuBarItemRenameField: View {
    @Environment(\.menuBarSearchPanel) private var panel
    @Environment(MenuBarSearchModel.self) private var model
    @FocusState private var isEditing: Bool

    let item: MenuBarItem

    var body: some View {
        TextField(item.autoDetectedName, text: renameDraft)
            .textFieldStyle(.plain)
            .foregroundStyle(.primary)
            .focused($isEditing)
            .textContentType(.none)
            .autocorrectionDisabled(true)
            .onSubmit {
                panel?.commitRename()
            }
            .onExitCommand {
                model.renameSession = nil
            }
            .onAppear {
                isEditing = true
            }
            .onDisappear {
                isEditing = false
            }
    }

    /// Binding into the draft of the active rename. Writes that arrive after
    /// the session has ended are dropped.
    private var renameDraft: Binding<String> {
        Binding(
            get: { model.renameSession?.draft ?? "" },
            set: { model.renameSession?.draft = $0 }
        )
    }
}
