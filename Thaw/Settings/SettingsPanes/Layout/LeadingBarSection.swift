//
//  LeadingBarSection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

struct LeadingBarSection: View {
    @Bindable var store: LeadingBarStore

    var body: some View {
        ThawSection("After the app’s menus") {
            Toggle("Show profiles and shortcuts on the left", isOn: $store.contents.isEnabled)
                .annotation("Puts them in the menu bar after the front app’s menus. When there is little room, profiles fold into a menu and the last shortcuts are left out.")
            if store.contents.isEnabled {
                Toggle("Show profiles", isOn: $store.contents.showsProfiles)
                ForEach(store.contents.shortcuts) { shortcut in
                    CustomItemActionRow(
                        action: shortcut,
                        showsTitle: false,
                        canRemove: true,
                        resolver: CustomItemActionResolver(),
                        change: { store.replaceShortcut($0) },
                        remove: { store.removeShortcut(id: shortcut.id) }
                    )
                }
                Button("Add Shortcut") {
                    store.addShortcut()
                }
                .buttonStyle(.settingsGlass)
            }
        }
        .thawAnimation(ThawMotion.settle, value: store.contents.shortcuts.map(\.id))
        .settingsSearchAnchor("layout.leadingBar")
    }
}
