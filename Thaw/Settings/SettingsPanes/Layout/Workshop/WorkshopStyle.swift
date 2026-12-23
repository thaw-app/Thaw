//
//  WorkshopStyle.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The Layout editor's two models, to compare on the same bar. The raw values are a stored setting: don't rename them.
nonisolated enum WorkshopStyle: String, CaseIterable {
    /// Every section on one bar, with a handle between each two, over a library of every app.
    case sections
    /// Each app in one place: the Visible ones on the bar, and the hidden sections' in a tray hanging from it.
    case pocket

    /// The stored choice, or the Pocket when none or an unknown one is stored.
    init(stored: String?) {
        self = stored.flatMap(Self.init(rawValue:)) ?? .pocket
    }

    static var current: Self {
        Self(stored: Defaults.string(forKey: .layoutWorkshopStyle))
    }

    func remember() {
        Defaults.set(rawValue, forKey: .layoutWorkshopStyle)
    }
}

/// The switch between the two models, at the top of the editor.
struct WorkshopStylePicker: View {
    let model: WorkshopModel

    var body: some View {
        ThawPillPicker(
            selection: Binding(get: { model.style }, set: { model.choose(style: $0) }),
            options: [
                ThawPillPicker.Option(WorkshopStyle.sections, title: "Sections", systemImage: "rectangle.split.3x1"),
                ThawPillPicker.Option(WorkshopStyle.pocket, title: "Pocket", systemImage: "tray"),
            ]
        )
        .accessibilityLabel(Text("Editor style"))
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
