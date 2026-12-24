//
//  ProfilesSettingsPreview.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

#if DEBUG
    import AppKit
    import SwiftUI
    import ThawUI

    /// Only for the canvas: made-up profiles, and what applying one would change.
    @MainActor
    enum ProfilePreviewSamples {
        static let work = ProfileMetadata(
            id: UUID(),
            name: "Work",
            createdAt: .distantPast,
            modifiedAt: .distantPast,
            associatedDisplayUUID: "0F0F0F0F-0000-4000-8000-000000000001",
            associatedDisplayName: "Studio Display"
        )
        static let focus = ProfileMetadata(
            id: UUID(),
            name: "Deep Focus",
            createdAt: .distantPast,
            modifiedAt: .distantPast,
            associatedSpaceKey: "preview-space",
            associatedSpaceName: "Desktop 2"
        )
        static let travel = ProfileMetadata(id: UUID(), name: "Travel", createdAt: .distantPast, modifiedAt: .distantPast)

        private static let clock = "com.example.clock:Clock"
        private static let weather = "com.example.weather:Weather"
        private static let music = "com.example.music:Music"
        private static let battery = "com.example.battery:Battery"
        private static let network = "com.example.network:Network"

        /// Puts the sample profiles in the list, with one that a Focus made active.
        static func fill(_ manager: ProfileManager) {
            manager.profiles = [work, focus, travel]
            manager.activeProfileID = focus.id
            manager.activationState = ProfileActivationState(
                activation: ProfileActivation(profileID: focus.id, source: .focus),
                focusProfileID: focus.id
            )
        }

        /// The saved profile behind a row, with items in two of its sections.
        static func profile(_ metadata: ProfileMetadata = work) -> Profile {
            let json = Data(#"{"id": "\#(metadata.id.uuidString)", "name": "\#(metadata.name)"}"#.utf8)
            guard var profile = try? JSONDecoder().decode(Profile.self, from: json) else {
                preconditionFailure("Could not create the preview profile")
            }
            profile.menuBarLayout.itemOrder = ["visible": [weather, network, battery, clock], "hidden": [music]]
            return profile
        }

        static var diff: ProfileLayoutDiff {
            var diff = ProfileLayoutDiff()
            diff.moves = [
                .init(item: item(weather), from: "hidden", to: "visible"),
                .init(item: item(music), from: "visible", to: "hidden"),
            ]
            diff.unavailable = [item("com.example.notes:Notes")]
            diff.reorderedSections = ["visible"]
            diff.settingChanges = [.init(key: "showOnHover", label: "Show on hover")]
            return diff
        }

        /// Pictures for the sample items, so the bar draws them without reading the real one.
        static var liveImages: [String: MenuBarItemDisplayImage] {
            let symbols = [clock: "clock", weather: "cloud.sun", music: "music.note", battery: "battery.100percent", network: "wifi"]
            return symbols.reduce(into: [:]) { images, entry in
                guard let symbol = NSImage(systemSymbolName: entry.value, accessibilityDescription: nil) else { return }
                images[MenuBarItemTag.canonicalPersistentIdentifier(entry.key)] = .icon(symbol)
            }
        }

        private static func item(_ identifier: String) -> ProfileLayoutDiff.Item {
            let (namespace, title) = ProfilePreviewModel.split(identifier)
            return .init(id: identifier, bundleID: namespace, title: title)
        }

        /// Stands in for the app: it answers what a profile would change with the sample changes,
        /// saves a profile's switches in the preview's own list, and refuses everything else, so
        /// nothing is applied to the menu bar.
        static func link(to manager: ProfileManager) -> SettingsRemote {
            weak var link: SettingsRemote?
            let remote = SettingsRemote { message in
                guard case let .request(id, _, payload) = message else { return }
                do {
                    let outcome = try answer(SettingsLinkPayload.decode(from: payload), manager: manager)
                    link?.answered(id: id, payload: SettingsLinkPayload.encode(ProfilesLink.Performed(outcome: outcome)), failure: nil)
                } catch {
                    link?.answered(id: id, payload: nil, failure: error.localizedDescription)
                }
            }
            link = remote
            return remote
        }

        private static func answer(_ action: ProfilePageAction?, manager: ProfileManager) throws -> ProfilePageOutcome {
            switch action {
            case let .preview(id):
                guard let metadata = manager.profiles.first(where: { $0.id == id }) else { break }
                return ProfilePageOutcome(preview: ProfilePreview(profile: profile(metadata), diff: diff))
            case let .edit(edit):
                try edit.apply(to: manager)
                return ProfilePageOutcome()
            default:
                break
            }
            throw ProfilePageFailure(message: "Not available in previews.")
        }
    }

    /// Draws parts of the Profiles page in the form they sit in in Settings, with the sample
    /// profiles, against a preview app state that is never started.
    struct ProfilesSettingsPreview<Content: View>: View {
        var suiteName = SettingsPreviewApp.defaultSuiteName
        var profilesDirectory = SettingsPreviewApp.defaultProfilesDirectory
        @ViewBuilder let content: (AppState) -> Content

        var body: some View {
            SettingsPagePreview(
                suiteName: suiteName,
                profilesDirectory: profilesDirectory,
                prepare: { ProfilePreviewSamples.fill($0.profileManager) },
                page: { appState in ThawForm { content(appState) } }
            )
        }
    }
#endif
