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
    let itemManager: MenuBarItemManager
    var arrangement: Arrangement = .folded

    /// Drag target published by LayoutBarContainer through layoutBarDragTargetChanged.
    @State private var dragTargetSection: MenuBarSection.Name?

    /// The items selected across this surface's bars, unless a host shares its own.
    @State private var ownSelection = LayoutSelectionModel(onMultiSelect: { FeatureTips.shared.noteMultiSelect() })
    /// The Layout window's selection, shared with its item list; nil uses this surface's own.
    var sharedSelection: LayoutSelectionModel?
    /// Spaced bars wrap their items onto rows instead of scrolling, as the Layout window's do.
    var wrapsRows = false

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
        VStack(alignment: .leading, spacing: ThawSpacing.gutter) {
            ForEach(enabledSections, id: \.self) { section in
                VStack(alignment: .leading, spacing: ThawSpacing.compact) {
                    HStack(alignment: .firstTextBaseline) {
                        sectionName(section)
                        Spacer(minLength: ThawSpacing.base)
                        sortMenu(section)
                    }
                    .padding(.horizontal, ThawSpacing.tight)
                    LayoutBar(imageCache: appState.imageCache, section: section, chrome: .card, selection: selection, wrapsRows: wrapsRows)
                }
                .onReceive(
                    NotificationCenter.default.publisher(for: .layoutBarDragTargetChanged)
                ) { note in
                    noteDragTarget(note, for: section)
                }
            }
        }
        .layoutBarsLoading(itemManager: itemManager)
    }

    private var folded: some View {
        VStack(spacing: 0) {
            ForEach(Array(enabledSections.enumerated()), id: \.element) { index, section in
                if index > 0 {
                    foldLine
                }
                row(section)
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
        .layoutBarsLoading(itemManager: itemManager)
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

    private func row(_ section: MenuBarSection.Name) -> some View {
        HStack(spacing: 0) {
            sectionName(section)
                .frame(minWidth: gutterWidth, alignment: .leading)
                .padding(.leading, ThawSpacing.inset)
            LayoutBar(imageCache: appState.imageCache, section: section, chrome: .bare, selection: selection)
            sortMenu(section)
                .padding(.horizontal, ThawSpacing.row)
                // A borderless menu draws in its color scheme's ink and ignores foregroundStyle, so it takes the bar's scheme.
                .environment(\.colorScheme, barInk)
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .layoutBarDragTargetChanged)
        ) { note in
            noteDragTarget(note, for: section)
        }
    }

    /// The section's name, on an accent wash while a drag hovers its bar.
    private func sectionName(_ section: MenuBarSection.Name) -> some View {
        Text(section.localized)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.primary)
            .background(
                Color.accentColor.opacity(dragTargetSection == section ? 0.22 : 0),
                in: RoundedRectangle(cornerRadius: ThawRadius.small)
            )
            .fixedSize()
            .accessibilityAddTraits(.isHeader)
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
