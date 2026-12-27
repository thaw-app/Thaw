//
//  LayoutSpacersRows.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Spacer rows use a collapsed disclosure rather than a separate card because tuning is infrequent.
struct LayoutSpacersRows: View {
    let spacerManager: MenuBarSpacerManager
    let undoManager: UndoManager

    var body: some View {
        if let failure = spacerManager.lastPersistenceFailure {
            SettingsWarningPill(
                title: "Spacers weren’t saved",
                message: "\(failure) The spacers below are in the menu bar now, but they will not come back after a restart.",
                systemImage: "exclamationmark.triangle.fill",
                tint: .orange
            )
        }

        ForEach(spacerManager.spacers) { spacer in
            LabeledContent {
                HStack(spacing: ThawSpacing.inset) {
                    ThawPicker(
                        "Spacer mark",
                        selection: Binding(
                            get: { spacer.mark },
                            set: { spacerManager.setMark($0, for: spacer.id, undoManager: undoManager) }
                        )
                    ) {
                        ForEach(MenuBarSpacer.Mark.allCases) { mark in
                            Text(mark.title).tag(mark)
                        }
                    }
                    .labelsHidden()
                    .help("Show a line, a dot or a symbol in the spacer instead of an empty gap.")
                    ColorPicker(
                        "Spacer color",
                        selection: Binding(
                            get: { spacer.color.map { Color(cgColor: $0.cgColor) } ?? .clear },
                            set: { newColor in
                                spacerManager.setColor(NSColor(newColor).cgColor, for: spacer.id)
                            }
                        ),
                        supportsOpacity: true
                    )
                    .labelsHidden()
                    .help(
                        spacer.mark == .empty
                            ? Text("Fill the spacer with a color. Fully transparent renders as an empty gap.")
                            : Text("Color the spacer’s mark. Fully transparent uses the menu bar’s color.")
                    )
                    ThawSlider(
                        value: Binding(get: { Double(spacer.width) }, set: { spacerManager.setWidth(CGFloat($0), for: spacer.id, undoManager: undoManager) }),
                        in: Double(MenuBarSpacer.minWidth) ... Double(MenuBarSpacer.maxWidth),
                        step: 4
                    ) {
                        Text(verbatim: "\(Int(spacer.width)) pt")
                            .monospacedDigit()
                    }
                    Button {
                        spacerManager.removeSpacer(id: spacer.id, undoManager: undoManager)
                    } label: {
                        Image(systemName: "trash")
                            .hoverWashIcon()
                    }
                    .buttonStyle(.plain)
                    .help("Remove this spacer")
                    .accessibilityLabel("Remove this spacer")
                }
            } label: {
                Text("Spacer")
            }
            if spacer.mark == .text {
                TextField(
                    "Text",
                    text: Binding(
                        get: { spacer.text },
                        set: { spacerManager.setText($0, for: spacer.id, undoManager: undoManager) }
                    )
                )
            }
        }

        Button("Add Spacer") {
            spacerManager.addSpacer(undoManager: undoManager)
        }
        .buttonStyle(.settingsGlass)
        .annotation(
            "Inserts an empty gap item into the menu bar.",
            more: "To move it, hold ⌘ Command and drag it in the menu bar, like any other item."
        )
    }
}
