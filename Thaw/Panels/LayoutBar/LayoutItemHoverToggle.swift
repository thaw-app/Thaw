//
//  LayoutItemHoverToggle.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// One item's hover switch, in the bars' inspector and the Layout window's editor.
struct LayoutItemHoverToggle: View {
    let identifier: String

    var body: some View {
        // Read so a write from the item's menu redraws the switch.
        _ = MenuBarItemSwitchRevision.shared.value
        return Toggle("Show name and details on hover", isOn: Binding(
            get: { MenuBarItemHoverReadouts.isOn(for: identifier) },
            set: { MenuBarItemHoverReadouts.setOn($0, for: identifier) }
        ))
        .help("Turn this off and hovering over the item in the menu bar shows neither its name nor its details.")
    }
}
