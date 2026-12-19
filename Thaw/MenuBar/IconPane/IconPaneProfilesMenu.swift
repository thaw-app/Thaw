//
//  IconPaneProfilesMenu.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// The sidebar's Profiles: the active profile's name at the row's end, and on a click a menu of the profiles under it.
/// The pane under the icon has a page of them instead.
struct IconPaneProfilesRow: View {
    let state: IconPaneState
    let content: IconPaneContent
    let run: (IconPaneCommand) -> Void
    @State private var isHovered = false

    var body: some View {
        let active = content.profiles.first(where: \.isActive)?.name
        Button {
            run(.profilesMenu)
        } label: {
            HStack(spacing: ThawSpacing.base) {
                PanelIcon(systemName: "person.crop.rectangle.stack", isActive: false)
                Text("Profiles")
                Spacer(minLength: ThawSpacing.base)
                if let active {
                    Text(verbatim: active)
                        .foregroundStyle(ThawInk.supporting)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(ThawInk.supporting)
                    .accessibilityHidden(true)
            }
            .panelRowPadding()
            .contentShape(Rectangle())
        }
        .buttonStyle(PanelRowButtonStyle(isHovered: isHovered, isFocused: state.focus == .profiles))
        .modifier(PointerHover(isHovering: $isHovered))
        .background(IconPaneMenuAnchor { state.profilesAnchor = $0 })
        .accessibilityLabel(Text("Profiles"))
        .accessibilityValue(Text(verbatim: active ?? ""))
    }
}

/// The sidebar's Profiles menu: every profile, the active one checked. Choosing one applies it, unless it's active or
/// another is being applied.
enum IconPaneProfilesMenu {
    static func menu(for content: IconPaneContent, run: @escaping (IconPaneCommand) -> Void) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for profile in content.profiles {
            let item = ClosureMenuItem(title: profile.name, isEnabled: IconPaneKeys.canApply(profile, in: content)) {
                run(.applyProfile(profile.id))
            }
            item.state = profile.isActive ? .on : .off
            menu.addItem(item)
        }
        return menu
    }
}
