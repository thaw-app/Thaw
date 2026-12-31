//
//  ProfileChangesSection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// What applying the selected profile would change, then, apart from it, the button that
/// replaces the profile with the current setup.
struct ProfileChangesSection: View {
    @Environment(AppState.self) private var appState

    /// The selected profile's name, which the headings carry since the list can be scrolled away.
    let name: String
    let profile: Profile?
    let diff: ProfileLayoutDiff?
    /// True until the selected profile has been read, so nothing is said about it, or saved into it, before.
    var awaitsPreview = false
    var isApplying = false
    let update: (ProfileManager.ProfileUpdateScope) -> Void
    let updateAll: () -> Void

    /// Read when the profile or the bar's layout changes, so drawing doesn't walk the item cache.
    @State private var liveImages: [String: MenuBarItemDisplayImage] = [:]

    var body: some View {
        ThawSection("What applying “\(name)” changes") {
            if let profile {
                ProfilePreviewView(profile: profile, diff: diff, liveImages: liveImages, isInline: true)
            } else if !awaitsPreview {
                Text("This profile couldn't be read.")
                    .foregroundStyle(ThawInk.supporting)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
            }
        }
        ThawSection("Replace “\(name)” with your current setup") {
            ThawMenu(
                primaryAction: { update(.all) },
                content: {
                    Button("Update Layout Only") { update(.layoutOnly) }
                    Button("Update Settings Only") { update(.configurationOnly) }
                    Divider()
                    Button("Update Settings in Every Profile", action: updateAll)
                },
                title: {
                    Label("Update from Menu Bar", systemImage: "menubar.arrow.down.rectangle")
                }
            )
            .help("Save the menu bar's current layout and settings into this profile")
            .disabled(isApplying || awaitsPreview)
        }
        .onChange(of: profile?.id, initial: true) {
            liveImages = ProfilePreviewModel.liveImages(in: appState)
        }
        .onChange(of: appState.itemInventory.itemCache) {
            liveImages = ProfilePreviewModel.liveImages(in: appState)
        }
    }
}

#if DEBUG
    /// The preview's bar holds no items, so the profile's bar is drawn empty here. "Profile preview"
    /// in ProfilePreviewView.swift draws one with items.
    #Preview("What applying changes") {
        ProfilesSettingsPreview { _ in
            ProfileChangesSection(
                name: ProfilePreviewSamples.work.name,
                profile: ProfilePreviewSamples.profile(),
                diff: ProfilePreviewSamples.diff,
                update: { _ in /* Preview only. */ },
                updateAll: { /* Preview only. */ }
            )
        }
    }

    #Preview("Unreadable profile") {
        ProfilesSettingsPreview { _ in
            ProfileChangesSection(
                name: ProfilePreviewSamples.work.name,
                profile: nil,
                diff: nil,
                update: { _ in /* Preview only. */ },
                updateAll: { /* Preview only. */ }
            )
        }
    }
#endif
