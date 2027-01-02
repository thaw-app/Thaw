//
//  FoldedMenuBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import MenuBarModel
import SwiftUI
import ThawUI

/// Simple Mode folds sections into one surface; the Layout pane spaces them into cards.
struct FoldedMenuBar: View {
    enum Arrangement {
        /// Simple Mode stacks gapless bars on one surface with a section-name gutter.
        case folded
        /// Separate Layout pane cards with names above let long sections use the full width.
        case spaced
    }

    @Environment(AppState.self) private var appState
    @Environment(\.layoutEditPhase) private var editPhase
    let itemManager: MenuBarItemManager
    var arrangement: Arrangement = .folded

    /// Drag target published by LayoutBarContainer through layoutBarDragTargetChanged.
    @State private var dragTargetSection: MenuBarSection.Name?
    /// The menu bar width a drag over Visible's bar would add to it.
    @State private var incomingVisibleWidth: CGFloat = 0

    /// The items selected across this surface's bars, unless a host shares its own.
    @State private var ownSelection = LayoutSelectionModel(onMultiSelect: { FeatureTips.shared.noteMultiSelect() })
    /// The Layout window's selection, shared with its item list; nil uses this surface's own.
    var sharedSelection: LayoutSelectionModel?
    /// The bars wrap their items onto rows instead of scrolling, as the Layout page's and window's do.
    var wrapsRows = false
    /// macOS is leaving items off the bar, as the hosting page's warning has settled it.
    var isOutOfRoom = false
    var isEditable = true

    private var selection: LayoutSelectionModel {
        sharedSelection ?? ownSelection
    }

    /// Fits "Always Hidden" at caption size in the shipped languages.
    private let gutterWidth: CGFloat = 92

    private var shape: some InsettableShape {
        RoundedRectangle(
            cornerRadius: ThawRadius.card,
            style: .continuous
        )
    }

    private var enabledSections: [MenuBarSection.Name] {
        MenuBarSection.Name.allCases.filter { section in
            appState.menuBarManager.section(withName: section)?.isEnabled == true
        }
    }

    var body: some View {
        switch arrangement {
        case .folded: folded
        case .spaced: spaced
        }
    }

    private var spaced: some View {
        let counts = LayoutSectionCounts.counts(in: enabledSections, appState: appState)
        return VStack(alignment: .leading, spacing: ThawSpacing.gutter) {
            ForEach(enabledSections, id: \.self) { section in
                let count = counts[section] ?? 0
                VStack(alignment: .leading, spacing: ThawSpacing.compact) {
                    HStack(alignment: .firstTextBaseline) {
                        LayoutSectionTitle(section: section, count: count, room: room(for: section), isDropTarget: dragTargetSection == section)
                        Spacer(minLength: ThawSpacing.base)
                        sortMenu(section)
                    }
                    // In line with the other pages' headings, which sit at their rows' text.
                    .padding(.horizontal, FormCardWidth.contentInset)
                    LayoutBar(section: section, chrome: .card, selection: selection, wrapsRows: wrapsRows, isEmpty: count == 0, isEditable: isEditable)
                }
                .background(LayoutSectionDropZone(section: section))
                .onReceive(
                    NotificationCenter.default.publisher(for: .layoutBarDragTargetChanged)
                ) { note in
                    noteDragTarget(note, for: section)
                }
            }
        }
        .layoutBarsLocked(!isEditable)
        .layoutBarsLoading(itemManager: itemManager)
        .onReceive(NotificationCenter.default.publisher(for: .layoutBarDragTargetChanged), perform: noteIncomingWidth)
    }

    private func noteIncomingWidth(_ note: Notification) {
        if let width = LayoutDragTarget.incomingWidth(after: note, for: .visible) {
            incomingVisibleWidth = width
        }
    }

    /// The menu bar's room, in Visible's heading only.
    private func room(for section: MenuBarSection.Name) -> LayoutRoom? {
        guard section == .visible else { return nil }
        return editPhase.shownRoom(LayoutRoom.live(appState: appState, incomingWidth: incomingVisibleWidth, isOutOfRoom: isOutOfRoom))
    }

    private var folded: some View {
        let counts = LayoutSectionCounts.counts(in: enabledSections, appState: appState)
        return VStack(spacing: 0) {
            ForEach(Array(enabledSections.enumerated()), id: \.element) { index, section in
                if index > 0 {
                    foldLine
                }
                row(section, count: counts[section] ?? 0)
            }
        }
        .menuBarItemContainer(appState: appState)
        .containerShape(shape)
        .clipShape(shape)
        .contentShape([.interaction, .focusEffect], shape)
        .overlay {
            shape
                .strokeBorder(.separator.opacity(0.5), lineWidth: 0.5)
        }
        .thawShadow(.raised)
        .layoutBarsLocked(!isEditable)
        .layoutBarsLoading(itemManager: itemManager)
        .onReceive(NotificationCenter.default.publisher(for: .layoutBarDragTargetChanged), perform: noteIncomingWidth)
    }

    private var barInk: ColorScheme {
        let prefersDarkInk = MenuBarStyleTint.prefersDarkInk(
            appState.menuBarManager.averageColorInfo,
            tintedBy: appState.appearanceManager.configuration.current,
            screen: nil
        )
        return prefersDarkInk ? .light : .dark
    }

    private var foldLine: some View {
        Rectangle()
            .fill(.separator.opacity(0.5))
            .frame(height: 0.5)
    }

    private func row(_ section: MenuBarSection.Name, count: Int) -> some View {
        HStack(spacing: 0) {
            LayoutSectionTitle(section: section, count: count, room: room(for: section), isDropTarget: dragTargetSection == section, stacksCount: true)
                .frame(width: gutterWidth, alignment: .leading)
                .padding(.leading, ThawSpacing.inset)
            LayoutBar(section: section, chrome: .bare, selection: selection, wrapsRows: wrapsRows, isEmpty: count == 0, isEditable: isEditable)
            sortMenu(section)
                .padding(.horizontal, ThawSpacing.row)
                // A borderless menu draws in its color scheme's ink and ignores foregroundStyle, so it takes the bar's scheme.
                .environment(\.colorScheme, barInk)
        }
        .background(LayoutSectionDropZone(section: section))
        .onReceive(
            NotificationCenter.default.publisher(for: .layoutBarDragTargetChanged)
        ) { note in
            noteDragTarget(note, for: section)
        }
    }

    private func sortMenu(_ section: MenuBarSection.Name) -> some View {
        Menu {
            Button("Sort A–Z") {
                itemManager.sortItems(in: section, direction: .ascending)
            }
            Button("Sort Z–A") {
                itemManager.sortItems(in: section, direction: .descending)
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(!isEditable)
        .accessibilityLabel("Sort \(section.localizedName) items")
        .help("Sort this section by name. Groups stay together.")
    }

    private func noteDragTarget(_ note: Notification, for section: MenuBarSection.Name) {
        let raw = note.userInfo?["section"] as? String
        let active = note.userInfo?["active"] as? Bool ?? false
        guard let raw,
              let name = MenuBarSection.Name(rawValue: raw),
              name == section
        else {
            if dragTargetSection == section {
                dragTargetSection = nil
            }
            return
        }
        dragTargetSection = active ? name : nil
    }
}
