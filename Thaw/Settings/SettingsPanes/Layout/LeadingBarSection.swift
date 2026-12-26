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
            Toggle("Show hidden items on the left", isOn: $store.contents.isEnabled)
                .annotation("Keeps your Hidden items in the menu bar after the front app’s menus. When they don’t all fit, a button opens the Thaw Bar.")
        }
        .settingsSearchAnchor("layout.leadingBar")
    }
}
