//
//  ProfilesSettingsPreviewTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

#if DEBUG
    import AppKit
    import SwiftUI
    import Testing
    @testable import Thaw

    /// As in SettingsPagePreviewTests, each test puts the settings link back before it first suspends.
    @MainActor
    @Suite("Profiles settings previews", .serialized, .scratchDefaults)
    struct ProfilesSettingsPreviewTests {
        private static let size = CGSize(width: 760, height: 720)

        /// A scratch suite and profiles folder, removed after body.
        private func withScratch(_ body: (_ suite: String, _ profiles: URL) async throws -> Void) async rethrows {
            let suite = ScratchDefaults.name("profiles-previews")
            let profiles = FileManager.default.temporaryDirectory
                .appending(path: "ThawTestProfiles/\(UUID().uuidString)", directoryHint: .isDirectory)
            defer {
                ScratchDefaults.remove(suite)
                try? FileManager.default.removeItem(at: profiles)
            }
            try await body(suite, profiles)
        }

        /// Runs body, which must not suspend, and puts the settings link back after it.
        private func withPreviewLink<T>(_ body: () -> T) -> T {
            let previous = SettingsRemote.current
            defer { SettingsRemote.current = previous }
            return body()
        }

        /// A preview profile manager with the sample profiles, and the app state that owns it.
        private func sampleState(suite: String, profiles: URL) -> AppState {
            withPreviewLink {
                let appState = SettingsPreviewApp.make(suiteName: suite, profilesDirectory: profiles)
                ProfilePreviewSamples.fill(appState.profileManager)
                return appState
            }
        }

        @Test("The stand-in answers what a profile would change, and saves its switches in the preview's list")
        func linkAnswers() async throws {
            try await withScratch { suite, profiles in
                let manager = sampleState(suite: suite, profiles: profiles).profileManager
                let link = ProfilePreviewSamples.link(to: manager)
                let work = ProfilePreviewSamples.work.id

                let preview = try await ProfilesLink.run(.preview(id: work), via: link).outcome.preview
                #expect(preview?.profile.name == "Work")
                #expect(preview?.diff == ProfilePreviewSamples.diff)

                _ = try await ProfilesLink.run(.edit(.layoutBehavior(keepsChanges: false, reappliesAtLaunch: nil, profile: work)), via: link)
                #expect(manager.profiles.first { $0.id == work }?.keepsLayoutChanges == false)
            }
        }

        @Test("The stand-in refuses to apply, create or delete a profile, or to preview one it doesn't have")
        func linkRefuses() async {
            await withScratch { suite, profiles in
                let manager = sampleState(suite: suite, profiles: profiles).profileManager
                let link = ProfilePreviewSamples.link(to: manager)
                let work = ProfilePreviewSamples.work.id
                let refused: [ProfilePageAction] = [
                    .apply(id: work, spacingRelaunchApproved: true), .create(name: "New"), .delete(id: work), .preview(id: UUID()),
                ]
                for action in refused {
                    await #expect(throws: SettingsRequestError.failed("Not available in previews.")) {
                        try await ProfilesLink.run(action, via: link)
                    }
                }
                #expect(manager.profiles.count == 3, "the list is as it was")
                #expect(manager.activeProfileID == ProfilePreviewSamples.focus.id)
                #expect(manager.layoutTask == nil, "no layout was started")
            }
        }

        @Test("The Profiles page preview lists the sample profiles")
        func pageDraws() async {
            await withScratch { suite, profiles in
                let page = withPreviewLink {
                    OffscreenRender(
                        SettingsPagePreview(
                            suiteName: suite,
                            profilesDirectory: profiles,
                            prepare: { ProfilePreviewSamples.fill($0.profileManager) },
                            page: { appState in
                                ProfileSettingsPane(
                                    profileManager: appState.profileManager,
                                    remote: ProfilePreviewSamples.link(to: appState.profileManager)
                                )
                            }
                        ),
                        size: Self.size
                    )
                }
                await expectShows(["Deep Focus is active", "Work", "Travel"], on: page)
            }
        }

        @Test("Section previews draw in the page's form with the sample profiles")
        func sectionDraws() async {
            await withScratch { suite, profiles in
                let section = withPreviewLink {
                    OffscreenRender(
                        ProfilesSettingsPreview(suiteName: suite, profilesDirectory: profiles) { appState in
                            ActiveProfileCard(profileManager: appState.profileManager) { _ in /* Nothing to pick. */ }
                            ProfileChangesSection(
                                name: ProfilePreviewSamples.work.name,
                                profile: ProfilePreviewSamples.profile(),
                                diff: ProfilePreviewSamples.diff,
                                update: { _ in /* Nothing to update. */ },
                                updateAll: { /* Nothing to update. */ }
                            )
                        },
                        size: Self.size
                    )
                }
                await expectShows(["Deep Focus is active", "Your Focus", "What will change", "Weather"], on: section)
            }
        }

        /// Waits for the view to show words, and checks it does.
        private func expectShows(
            _ words: [String],
            on page: OffscreenRender<some View>,
            sourceLocation: SourceLocation = #_sourceLocation
        ) async {
            await page.settle { words.allSatisfy(page.shows) }
            let missing = words.filter { !page.shows($0) }
            #expect(missing.isEmpty, "missing \(missing)", sourceLocation: sourceLocation)
        }
    }
#endif
