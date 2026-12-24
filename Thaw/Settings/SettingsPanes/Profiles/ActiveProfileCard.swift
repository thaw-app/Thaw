//
//  ActiveProfileCard.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The top of the Profiles page while something switches profiles by itself, as ActiveProfileSummary
/// puts it, with the rule that applied the active profile checked. A rule shows its profile's switches.
struct ActiveProfileCard: View {
    @Environment(AppState.self) private var appState
    let profileManager: ProfileManager
    /// Picks a profile on the page, so its switches show under the list.
    let select: (UUID) -> Void

    /// Read when the active profile or its reason changes, not on every draw: reading the Space walks every display's Spaces.
    @State private var place = Place()

    private struct Place: Equatable {
        var spaceKey: String?
        var displayUUID: String?
    }

    var body: some View {
        if let summary = ActiveProfileSummary.make(
            activeProfileID: profileManager.activeProfileID,
            state: profileManager.activationState,
            profiles: profileManager.profiles,
            spaceKey: place.spaceKey,
            displayUUID: place.displayUUID
        ) {
            card(summary)
                .onChange(of: profileManager.activationState, initial: true) { readPlace() }
                .onChange(of: profileManager.activeProfileID) { readPlace() }
        }
    }

    private func card(_ summary: ActiveProfileSummary) -> some View {
        ThawSection {
            VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                Text("\(summary.profileName) is active")
                    .font(ThawType.label)
                if let reason = summary.reason {
                    Text(reason.sentence)
                        .font(ThawType.detail)
                        .foregroundStyle(ThawInk.supporting)
                }
            }
            .accessibilityElement(children: .combine)
            ForEach(summary.rules) { rule in
                ActiveProfileRuleRow(rule: rule) { open(rule) }
            }
        } footer: {
            if !summary.rules.isEmpty {
                Text("A Space takes priority over a display, and a Focus filter over both.")
                    .font(ThawType.footnote)
                    .foregroundStyle(ThawInk.supporting)
            }
        }
    }

    private func readPlace() {
        place = Place(
            spaceKey: SpaceInfo.activeSpace().persistentKey,
            displayUUID: appState.settings.displaySettings.activeMenuBarDisplayUUID
        )
    }

    private func open(_ rule: ActiveProfileRule) {
        select(rule.profileID)
        appState.navigationState.requestedSettingsRow = "profiles.switching"
    }
}

/// One rule that applies now: what it follows and the profile it switches to, checked when it applied the active one.
private struct ActiveProfileRuleRow: View {
    let rule: ActiveProfileRule
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: ThawSpacing.base) {
                Image(systemName: "checkmark")
                    .font(ThawType.detail.weight(.semibold))
                    .foregroundStyle(.tint)
                    .opacity(rule.applied ? 1 : 0)
                    .accessibilityHidden(true)
                Text(rule.kind.title)
                Spacer(minLength: ThawSpacing.base)
                Text(rule.profileName)
                    .foregroundStyle(ThawInk.supporting)
                Image(systemName: "chevron.forward")
                    .font(ThawType.caption)
                    .foregroundStyle(ThawInk.supporting)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(rule.applied ? .isSelected : [])
        .help("Show what switches to \(rule.profileName)")
    }
}

extension ActiveProfileSummary.Reason {
    var sentence: LocalizedStringResource {
        switch self {
        case .you: "Chosen by you."
        case .focus: "Applied by your Focus."
        case .thisSpace: "Applied by this Space."
        case .anotherSpace: "Applied by another Space."
        case .thisDisplay: "Applied by this display."
        case .anotherDisplay: "Applied by another display."
        case .restoredAtLaunch: "Restored when \(Constants.displayName) started."
        }
    }
}

extension ActiveProfileRule.Kind {
    var title: LocalizedStringResource {
        switch self {
        case .focus: "Your Focus"
        case .space: "This Space"
        case .display: "This display"
        }
    }
}

#if DEBUG
    /// The Space and display rules depend on this Mac, so the sample is active because of a Focus.
    #Preview("Active profile") {
        ProfilesSettingsPreview { appState in
            ActiveProfileCard(profileManager: appState.profileManager) { _ in /* Preview only. */ }
        }
    }
#endif
