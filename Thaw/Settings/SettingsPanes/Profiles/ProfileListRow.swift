//
//  ProfileListRow.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// One profile in the Profiles list, drawn like a sidebar row.
struct ProfileListRow<Actions: View>: View {
    let profile: ProfileMetadata
    let isSelected: Bool
    let showsFocus: Bool
    let isActive: Bool
    let isApplying: Bool
    /// This row's profile is the one being applied.
    var showsApplyProgress = false
    let isEditing: Bool
    @Binding var editingName: String
    let select: () -> Void
    let apply: () -> Void
    let commitRename: () -> Void
    @ViewBuilder let actions: () -> Actions

    private static var rowShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: ThawRadius.row, style: .continuous)
    }

    var body: some View {
        HStack(spacing: ThawSpacing.inset) {
            if isEditing {
                TextField("Profile name", text: $editingName, onCommit: commitRename)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 200)

                Button("Done", action: commitRename)
                    .buttonStyle(.settingsGlass)
            } else {
                Button(action: select) {
                    label
                }
                .buttonStyle(.plain)

                // The profile can turn active before its layout has run, so the spinner stays until the apply ends.
                if isActive, !showsApplyProgress {
                    Text("Active")
                        .foregroundStyle(ThawInk.supporting)
                } else {
                    // The spinner takes the button's place without moving the menu beside it.
                    Button("Apply to Menu Bar", action: apply)
                        .buttonStyle(.settingsGlass)
                        .disabled(isApplying)
                        .opacity(showsApplyProgress ? 0 : 1)
                        .overlay {
                            if showsApplyProgress {
                                ProgressView().controlSize(.small)
                            }
                        }
                }

                MoreActionsMenu(label: "More profile actions", content: actions)
            }
        }
        .padding(.horizontal, ThawSpacing.row)
        .frame(minHeight: 36)
        .thawSelectedFill(isSelected, in: Self.rowShape)
        .contentShape(Self.rowShape)
        .thawSelectionCue(isSelected: isSelected, in: Self.rowShape)
        .thawFocusRing(isSelected && showsFocus, in: Self.rowShape)
    }

    private var label: some View {
        HStack(spacing: ThawSpacing.inset) {
            Text(profile.name)
                .font(ThawType.body.weight(.semibold))
                .lineLimit(1)
            Text(AutomationSummary.switches(of: profile))
                .foregroundStyle(ThawInk.supporting)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }
}

#if DEBUG
    /// One row in each state it can be in.
    struct ProfileListRowStates: View {
        @State private var editingName = ProfilePreviewSamples.travel.name

        var body: some View {
            VStack(spacing: ThawSpacing.hairline) {
                row(ProfilePreviewSamples.work)
                row(ProfilePreviewSamples.focus, isSelected: true, isActive: true)
                row(ProfilePreviewSamples.travel, showsApplyProgress: true)
                row(ProfilePreviewSamples.travel, isEditing: true)
            }
        }

        private func row(
            _ profile: ProfileMetadata,
            isSelected: Bool = false,
            isActive: Bool = false,
            showsApplyProgress: Bool = false,
            isEditing: Bool = false
        ) -> some View {
            ProfileListRow(
                profile: profile,
                isSelected: isSelected,
                showsFocus: isSelected,
                isActive: isActive,
                isApplying: showsApplyProgress,
                showsApplyProgress: showsApplyProgress,
                isEditing: isEditing,
                editingName: $editingName,
                select: { /* Preview only. */ },
                apply: { /* Preview only. */ },
                commitRename: { /* Preview only. */ },
                actions: sampleActions
            )
        }

        private func sampleActions() -> some View {
            Button("Rename") { /* Preview only. */ }
        }
    }

    #Preview("Profile rows") {
        ProfileListRowStates()
            .padding()
            .frame(width: 560)
    }
#endif
