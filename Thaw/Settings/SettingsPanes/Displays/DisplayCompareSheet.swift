//
//  DisplayCompareSheet.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Two displays side by side with only the settings that differ. Read-only: the pages still edit them.
struct DisplayCompareSheet: View {
    @Environment(\.dismiss) private var dismiss

    let displays: [DisplaySettingsManager.DisplayInfo]
    let settings: [DisplaySetting]
    let configuration: (String) -> DisplayThawBarConfiguration
    let profileName: (String) -> String?

    @State private var firstID: String
    @State private var secondID: String

    init(
        displays: [DisplaySettingsManager.DisplayInfo],
        firstID: String,
        settings: [DisplaySetting],
        configuration: @escaping (String) -> DisplayThawBarConfiguration,
        profileName: @escaping (String) -> String?
    ) {
        self.displays = displays
        self.settings = settings
        self.configuration = configuration
        self.profileName = profileName
        _firstID = State(initialValue: firstID)
        _secondID = State(initialValue: Self.display(otherThan: firstID, in: displays) ?? firstID)
    }

    /// The display the second picker falls back to, so the two never name the same one.
    static func display(otherThan id: String, in displays: [DisplaySettingsManager.DisplayInfo]) -> String? {
        displays.first { $0.id != id }?.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Compare Displays")
                .font(ThawFont(.title2.bold()))
                .accessibilityAddTraits(.isHeader)
                .padding([.horizontal, .top], 20)

            Form {
                ThawSection {
                    ThawPicker("Display", selection: $firstID) {
                        choices(excluding: nil)
                    }
                    ThawPicker("Compared with", selection: $secondID) {
                        choices(excluding: firstID)
                    }
                }
                ThawSection("Settings that differ") {
                    differencesTable
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                // Read-only, so there is nothing to confirm: Return and Escape both close it.
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.thawProminent)
            }
            .padding([.horizontal, .bottom], 20)
        }
        .onExitCommand { dismiss() }
        // A minimum, not a size: the names and values are translated and grow with the text size.
        .frame(minWidth: 520, minHeight: 440)
        .onChange(of: firstID) { _, first in
            if secondID == first, let other = Self.display(otherThan: first, in: displays) {
                secondID = other
            }
        }
    }

    private func choices(excluding excluded: String?) -> some View {
        ForEach(displays.filter { $0.id != excluded }) { display in
            Text(verbatim: ProfileSwitchesSection.label(for: display)).tag(display.id)
        }
    }

    private func name(of id: String) -> String {
        displays.first { $0.id == id }?.name ?? ""
    }

    @ViewBuilder
    private var differencesTable: some View {
        let differences = DisplayComparison.differences(
            configuration(firstID),
            profile: profileName(firstID),
            configuration(secondID),
            profile: profileName(secondID),
            settings: settings
        )
        if differences.isEmpty {
            Text("These displays have the same settings.")
        } else {
            let first = name(of: firstID)
            let second = name(of: secondID)
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: ThawSpacing.gutter, verticalSpacing: ThawSpacing.base) {
                // Each value says its display to VoiceOver, so the column names are for sight only.
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    columnName(first)
                    columnName(second)
                }
                .accessibilityHidden(true)
                Divider()
                ForEach(differences, id: \.setting) { difference in
                    GridRow {
                        cell(Text(difference.setting.title))
                        cell(Text(verbatim: difference.first.text))
                            .accessibilityLabel(Text("\(first): \(difference.first.text)"))
                        cell(Text(verbatim: difference.second.text))
                            .accessibilityLabel(Text("\(second): \(difference.second.text)"))
                    }
                }
            }
        }
    }

    private func columnName(_ name: String) -> some View {
        Text(verbatim: name)
            .font(ThawType.label)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func cell(_ text: Text) -> some View {
        text.fixedSize(horizontal: false, vertical: true)
    }
}
