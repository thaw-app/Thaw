//
//  LayoutSectionChrome.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// A section's name, how many items it holds and, for Visible, the menu bar's room, read as one heading, on an
/// accent wash while a drag hovers it.
struct LayoutSectionTitle: View {
    let section: MenuBarSection.Name
    let count: Int
    var room: LayoutRoom?
    var isDropTarget = false
    /// The count and room under the name, wrapping in a narrow gutter, instead of beside it.
    var stacksCount = false

    var body: some View {
        let layout = stacksCount
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: ThawSpacing.compact))
        layout {
            Text(section.localized)
                .font(ThawType.caption.weight(.semibold))
                .foregroundStyle(.primary)
            Group {
                Text(Self.count(count))
                if let room {
                    if !stacksCount {
                        Text(verbatim: "·")
                            .accessibilityHidden(true)
                    }
                    Text(stacksCount ? room.shortText : room.text)
                }
            }
            .font(ThawType.caption)
            .lineLimit(1)
            .minimumScaleFactor(stacksCount ? 0.85 : 1)
            // On the one surface the heading sits on the bar's sampled color, so it takes the bar's own ink.
            .foregroundStyle(stacksCount ? AnyShapeStyle(.secondary) : AnyShapeStyle(ThawInk.supporting))
        }
        .background(
            Color.accentColor.opacity(isDropTarget ? 0.22 : 0),
            in: RoundedRectangle(cornerRadius: ThawRadius.small)
        )
        .fixedSize(horizontal: !stacksCount, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    static func count(_ count: Int) -> LocalizedStringResource {
        LocalizedStringResource(
            "^[\(count) item](inflect: true)",
            comment: "How many items a Layout section holds, beside its name"
        )
    }
}

/// The line an empty section's bar shows, saying what a drop there does.
struct LayoutSectionInvitation: View {
    let section: MenuBarSection.Name

    var body: some View {
        Text(Self.text(for: section))
            .font(ThawType.footnote)
            // Over the bar's sampled color, in the bar's own ink.
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .allowsHitTesting(false)
    }

    static func text(for section: MenuBarSection.Name) -> LocalizedStringResource {
        switch section {
        case .visible: LocalizedStringResource("Drag items here to show them.", comment: "In an empty Visible section of the Layout bars.")
        case .hidden: LocalizedStringResource("Drag items here to hide them.", comment: "In an empty Hidden section of the Layout bars.")
        case .alwaysHidden: LocalizedStringResource("Drag items here to always hide them.", comment: "In an empty Always Hidden section of the Layout bars.")
        }
    }
}

/// How many items each section's bar lists, as the bars read them.
@MainActor
enum LayoutSectionCounts {
    static func counts(in sections: [MenuBarSection.Name], appState: AppState) -> [MenuBarSection.Name: Int] {
        let inventory = DisplayedItemInventory.cache(appState: appState)
        return Dictionary(uniqueKeysWithValues: sections.map { section in
            (section, LayoutDisplayedItems.editorItems(in: section, from: inventory, appState: appState).count)
        })
    }
}

/// What a drag over the layout bars tells them, as LayoutBarContainer posts it.
enum LayoutDragTarget {
    /// The menu bar width the drag over section's bar would add there, after note: nil when note is about another
    /// section's bar, zero once the drag leaves.
    static func incomingWidth(after note: Notification, for section: MenuBarSection.Name) -> CGFloat? {
        guard note.userInfo?["section"] as? String == section.rawValue else { return nil }
        let active = note.userInfo?["active"] as? Bool ?? false
        return active ? note.userInfo?["incomingWidth"] as? CGFloat ?? 0 : 0
    }
}
