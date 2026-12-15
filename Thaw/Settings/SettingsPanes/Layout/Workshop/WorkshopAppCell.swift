//
//  WorkshopAppCell.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI

/// An app in the library or the Pocket's tray or lists, chosen and dragged as in Finder, with its menus.
struct WorkshopAppInteractions: ViewModifier {
    let model: WorkshopModel
    let app: IconPaneApp
    /// Where the stage draws it, which VoiceOver reads.
    let section: MenuBarSectionName
    /// The apps shown around it, in order, which a Shift-click runs along and a context menu's selection comes from.
    let apps: [IconPaneApp]
    /// Where the keyboard goes once it is clicked.
    let place: WorkshopFocus
    var focus: FocusState<WorkshopFocus?>.Binding
    /// Whether its tooltip names it. The tray names its apps on a line of its own, so theirs only say why one stays.
    var namesItself = true

    private var help: String {
        guard namesItself else { return app.lockReason ?? "" }
        return app.lockReason.map { "\(app.name)\n\($0)" } ?? app.name
    }

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .onHover { inside in
                if inside {
                    model.pointerEntered(app.id, in: .library)
                } else {
                    model.pointerLeft(app.id, in: .library)
                }
            }
            .onTapGesture {
                let flags = NSEvent.modifierFlags
                model.selection.click(app.id, command: flags.contains(.command), shift: flags.contains(.shift), in: apps.map(\.id))
                focus.wrappedValue = place
            }
            .gesture(
                DragGesture(minimumDistance: 3, coordinateSpace: .named(WorkshopSpace.name))
                    .onChanged { model.drag(app, from: .library, to: $0.location) }
                    .onEnded { _ in model.drop() },
                isEnabled: !app.isLocked
            )
            .help(Text(verbatim: help))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: app.name))
            .accessibilityValue(Text(section.localized))
            .accessibilityHint(Text(verbatim: app.lockReason ?? ""))
            .accessibilityAddTraits(model.selection.contains(app.id) ? .isSelected : [])
            .modifier(WorkshopAppActions(model: model, app: app, apps: apps))
    }
}

/// One app in the library as an icon with its name under it. A dot under the icon says it is on the bar, and Always
/// Hidden apps carry a quiet badge.
struct WorkshopAppCell: View {
    let model: WorkshopModel
    let app: IconPaneApp
    /// Where the stage draws it, for the marks.
    let section: MenuBarSectionName
    let isLead: Bool
    let isCarried: Bool

    private var isChosen: Bool {
        model.selection.contains(app.id)
    }

    /// Tinted while the pointer is on the app on the stage's bar, and grey while it is chosen.
    private var iconBackground: Color {
        if model.isLit(app.id, in: .library) {
            Color.accentColor.opacity(0.2)
        } else {
            Color.primary.opacity(isChosen ? 0.12 : 0)
        }
    }

    var body: some View {
        VStack(spacing: ThawSpacing.hairline) {
            WorkshopAppIcon(app: app, length: WorkshopLibrary.icon)
                .padding(ThawSpacing.compact)
                .background {
                    RoundedRectangle(cornerRadius: ThawRadius.row, style: .continuous)
                        .fill(iconBackground)
                }
                .overlay {
                    RoundedRectangle(cornerRadius: ThawRadius.row, style: .continuous)
                        .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                        .opacity(isLead ? 1 : 0)
                }
                .overlay(alignment: .bottomTrailing) {
                    if section == .alwaysHidden {
                        Image(systemName: "eye.slash.circle.fill")
                            .font(ThawType.caption)
                            .symbolRenderingMode(.hierarchical)
                            .foregroundStyle(.secondary)
                    }
                }
            Circle()
                .fill(Color.secondary)
                .frame(width: 4, height: 4)
                .opacity(section == .visible ? 1 : 0)
            Text(verbatim: app.name)
                .font(ThawType.caption)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .foregroundStyle(isChosen ? Color.white : Color.primary)
                .padding(.horizontal, ThawSpacing.tight)
                .background {
                    RoundedRectangle(cornerRadius: ThawRadius.small, style: .continuous)
                        .fill(Color(nsColor: .selectedContentBackgroundColor).opacity(isChosen ? 1 : 0))
                }
        }
        .frame(width: WorkshopLibrary.cell)
        .opacity(isCarried ? 0.4 : 1)
    }
}

/// One app as a row of the Pocket's lists: its icon and its name, chosen as a list row is.
struct WorkshopAppRow: View {
    static let icon: CGFloat = 20

    let model: WorkshopModel
    let app: IconPaneApp
    let isLead: Bool
    let isCarried: Bool

    var body: some View {
        let isChosen = model.selection.contains(app.id)
        let shape = RoundedRectangle(cornerRadius: ThawRadius.row, style: .continuous)
        HStack(spacing: ThawSpacing.base) {
            WorkshopAppIcon(app: app, length: Self.icon)
            Text(verbatim: app.name)
                .lineLimit(1)
                .foregroundStyle(isChosen ? Color.white : Color.primary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, ThawSpacing.base)
        .padding(.vertical, ThawSpacing.tight)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            shape.fill(Color(nsColor: .selectedContentBackgroundColor).opacity(isChosen ? 1 : 0))
        }
        .overlay {
            shape.strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2)
                .opacity(isLead ? 1 : 0)
        }
        .thawSelectionCue(isSelected: isChosen, in: shape)
        .opacity(isCarried ? 0.4 : 1)
    }
}

/// An app's icon and name, as the strip and the Pocket's toolbar show the one chosen.
struct WorkshopAppName: View {
    let app: IconPaneApp

    var body: some View {
        HStack(spacing: ThawSpacing.base) {
            WorkshopAppIcon(app: app, length: WorkshopStripView.icon)
            Text(verbatim: app.name)
                .font(ThawType.label)
                .lineLimit(1)
        }
    }
}
