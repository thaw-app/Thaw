//
//  IconVisibilityRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI

/// Turns the unified icon off on its own, leaving its design and the other widgets as they are.
struct IconVisibilityRow: View {
    private let controller: StatusIconWidgetController
    @AppStorage private var showsInMenuBar: Bool

    init(controller: StatusIconWidgetController) {
        self.controller = controller
        _showsInMenuBar = AppStorage(wrappedValue: true, WidgetKeys.showsInMenuBar, store: controller.defaults)
    }

    var body: some View {
        Toggle("Show in menu bar", isOn: $showsInMenuBar)
            .onChange(of: showsInMenuBar) { controller.setShowsInMenuBar(showsInMenuBar) }
    }
}
