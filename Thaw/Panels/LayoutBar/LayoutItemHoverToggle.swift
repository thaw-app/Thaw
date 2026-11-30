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
    /// MenuBarItemHoverReadouts isn't observable, so keep a copy and write through.
    @State private var isOn: Bool

    init(identifier: String) {
        self.identifier = identifier
        _isOn = State(initialValue: MenuBarItemHoverReadouts.isOn(for: identifier))
    }

    var body: some View {
        Toggle("Show name and details on hover", isOn: $isOn)
            .onChange(of: isOn) { _, isOn in
                MenuBarItemHoverReadouts.setOn(isOn, for: identifier)
            }
            .onChange(of: MenuBarItemSwitchRevision.shared.value) {
                isOn = MenuBarItemHoverReadouts.isOn(for: identifier)
            }
            .help("Turn this off and hovering over the item in the menu bar shows neither its name nor its details.")
    }
}
