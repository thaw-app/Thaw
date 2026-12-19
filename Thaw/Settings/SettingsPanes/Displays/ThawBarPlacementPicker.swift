//
//  ThawBarPlacementPicker.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Where a display shows hidden items: two picture cards for its Thaw Bar setting.
struct ThawBarPlacementPicker: View {
    @Binding var usesThawBar: Bool

    var body: some View {
        PictureChoiceCards(
            "Where hidden items appear",
            selection: $usesThawBar,
            choices: [false, true],
            name: { Text(Self.cardTitle(usesThawBar: $0)) },
            picture: ThawBarPlacementPicture.init
        )
    }

    static func cardTitle(usesThawBar: Bool) -> LocalizedStringResource {
        usesThawBar ? "In the \(Constants.displayName) Bar" : "In the menu bar"
    }

    /// The displays a note speaks of: the one Settings is on, another one by name, or new ones.
    enum NoteTarget: Equatable {
        case thisDisplay
        case display(String)
        case newDisplays
    }

    /// What the choice does on the displays it applies to.
    static func note(usesThawBar: Bool, on target: NoteTarget) -> LocalizedStringResource {
        switch (usesThawBar, target) {
        case (false, .thisDisplay):
            "When you reveal them, hidden items appear in the menu bar on this display."
        case (true, .thisDisplay):
            "When you reveal them, hidden items appear in the \(Constants.displayName) Bar below the menu bar on this display."
        case let (false, .display(name)):
            "When you reveal them, hidden items appear in the menu bar on \(name)."
        case let (true, .display(name)):
            "When you reveal them, hidden items appear in the \(Constants.displayName) Bar below the menu bar on \(name)."
        case (false, .newDisplays):
            "When you reveal them, hidden items appear in the menu bar on new displays."
        case (true, .newDisplays):
            "When you reveal them, hidden items appear in the \(Constants.displayName) Bar below the menu bar on new displays."
        }
    }
}

/// A display's top edge in miniature, in the style of the preview's stage: the menu bar and its items, with the
/// hidden ones in the accent colour, either among the others or in a small bar under the menu bar.
private struct ThawBarPlacementPicture: View {
    let usesThawBar: Bool

    private static let menuBarHeight: CGFloat = 11
    private static let itemSide: CGFloat = 5

    var body: some View {
        VStack(alignment: .trailing, spacing: ThawSpacing.tight) {
            HStack(spacing: ThawSpacing.tight) {
                Capsule().fill(.primary.opacity(0.35)).frame(width: 14, height: 3)
                Spacer(minLength: 0)
                if !usesThawBar {
                    hiddenItems
                }
                items(count: 3, style: .primary.opacity(0.5))
            }
            .padding(.horizontal, ThawSpacing.compact)
            .frame(height: Self.menuBarHeight)
            .background(.primary.opacity(0.1))

            if usesThawBar {
                hiddenItems
                    .padding(.horizontal, ThawSpacing.compact)
                    .frame(height: Self.menuBarHeight)
                    .background(.primary.opacity(0.1), in: Capsule())
                    .overlay(Capsule().strokeBorder(.primary.opacity(0.15), lineWidth: 0.5))
                    .padding(.trailing, ThawSpacing.compact)
            }
            Spacer(minLength: 0)
        }
    }

    private var hiddenItems: some View {
        items(count: 3, style: Color.accentColor)
    }

    private func items(count: Int, style: some ShapeStyle) -> some View {
        HStack(spacing: ThawSpacing.tight) {
            ForEach(0 ..< count, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(style)
                    .frame(width: Self.itemSide, height: Self.itemSide)
            }
        }
    }
}

#if DEBUG
    #Preview("Where hidden items appear") {
        @Previewable @State var usesThawBar = false
        ThawForm {
            ThawSection("Where hidden items appear") {
                ThawBarPlacementPicker(usesThawBar: $usesThawBar)
            }
        }
        .frame(width: 560, height: 240)
    }
#endif
