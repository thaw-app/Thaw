//
//  StaleEntriesSheet.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

struct StaleEntriesSheet: View {
    typealias Entry = StaleMenuBarEntries.Entry

    let entries: [Entry]
    /// Disables the checkboxes and buttons.
    var isRemoving: Bool
    var errorMessage: String?
    var onCancel: () -> Void
    var onRemove: (Set<Entry>) -> Void

    @State private var unchecked: Set<Entry>

    /// unsure entries start unchecked.
    init(
        entries: [Entry],
        unsure: Set<Entry> = [],
        isRemoving: Bool,
        errorMessage: String? = nil,
        onCancel: @escaping () -> Void,
        onRemove: @escaping (Set<Entry>) -> Void
    ) {
        self.entries = entries
        self.isRemoving = isRemoving
        self.errorMessage = errorMessage
        self.onCancel = onCancel
        self.onRemove = onRemove
        _unchecked = State(initialValue: unsure)
    }

    private var checked: Set<Entry> {
        Set(entries).subtracting(unchecked)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.gutter) {
            Text("Apps no longer on this Mac")
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)

            Text("Review this list. These apps look uninstalled, but the check can be wrong. Apps \(Constants.displayName) could not check start unchecked. Uncheck anything you still use.")
                .fixedSize(horizontal: false, vertical: true)
                .fontWeight(.medium)

            Text("\(Constants.displayName) backs up macOS's menu bar app list, removes the checked apps from it, then restarts Control Center and the menu bar, which blink for a few seconds, and relaunches itself.")
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(.secondary)

            ScrollView {
                VStack(alignment: .leading, spacing: ThawSpacing.inset) {
                    ForEach(entries, id: \.self) { entry in
                        Toggle(entry.name, isOn: Binding(
                            get: { !unchecked.contains(entry) },
                            set: { isChecked in
                                if isChecked {
                                    unchecked.remove(entry)
                                } else {
                                    unchecked.insert(entry)
                                }
                            }
                        ))
                        .toggleStyle(.checkbox)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(entry.name)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 280)
            .disabled(isRemoving)

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .textSelection(.enabled)
            }

            HStack(spacing: ThawSpacing.compact) {
                if isRemoving {
                    ProgressView().controlSize(.small)
                        .accessibilityLabel("Removing")
                }
                Spacer()
                Button("Cancel", action: onCancel)
                    .keyboardShortcut(.cancelAction)
                    .buttonStyle(.settingsGlass)
                    .disabled(isRemoving)
                Button(String(AttributedString(localized: "Remove ^[\(checked.count) App](inflect: true) from the List").characters), role: .destructive) {
                    onRemove(checked)
                }
                .buttonStyle(.thawProminent)
                .disabled(checked.isEmpty || isRemoving)
            }
        }
        // A failed removal leaves focus where it was.
        .onChange(of: errorMessage) {
            if let errorMessage {
                AccessibilityAnnouncements.post(errorMessage)
            }
        }
        .padding(20)
        // A minimum, not a width: the buttons and body copy are translated.
        .frame(minWidth: 460)
        .interactiveDismissDisabled(isRemoving)
    }
}
