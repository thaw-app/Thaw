//
//  SettingsLink+Onboarding.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import ThawUI

/// The welcome and access window in the settings process. Finishing it launches Thaw, which only the
/// app may do, so the process hands the outcome to the app and closes the window when the app says so.
enum OnboardingLink {
    /// Asked of the app: finish the welcome or the access screen.
    static let finish = "onboarding.finish"

    struct Finish: Codable, Equatable {
        /// The welcome's choices, or nil for the access screen alone.
        var outcome: Outcome?
    }

    struct Outcome: Codable, Equatable {
        var checksForUpdates: Bool
        var downloadsUpdates: Bool

        init(_ outcome: OnboardingOutcome) {
            checksForUpdates = outcome.automaticUpdates.checks
            downloadsUpdates = outcome.automaticUpdates.downloads
        }

        var choices: OnboardingOutcome {
            OnboardingOutcome(automaticUpdates: AutomaticUpdates(checks: checksForUpdates, downloads: downloadsUpdates))
        }
    }

    struct Answer: Codable, Equatable {
        /// False when the app still lacks the access it needs and keeps asking for it.
        var closesWindow: Bool
    }

    static func app(_ appState: AppState) -> SettingsAppFeature {
        SettingsAppFeature(requests: [
            finish: SettingsLinkPayload.answering(Finish.self) { [weak appState] in appState?.completeFinish($0) },
        ])
    }
}

extension AppState {
    /// Finishes the welcome, through the app when called in the settings process.
    func finishOnboarding(outcome: OnboardingOutcome) {
        finish(OnboardingLink.Finish(outcome: OnboardingLink.Outcome(outcome)))
    }

    /// Finishes the access screen, with access granted or Reduced mode chosen.
    func finishAccessRecovery() {
        finish(OnboardingLink.Finish())
    }

    private func finish(_ request: OnboardingLink.Finish) {
        guard SettingsProcessApp.isRequested else {
            _ = completeFinish(request)
            return
        }
        // A first onboarding ends on Layout, which the app itself can be the one to show.
        LayoutRemote.yieldActivation()
        Task { [weak self] in
            // Settings, when finishing opens it, arrives before this answer, so the process always keeps a window.
            let answer: OnboardingLink.Answer? = try? await SettingsRemote.current?.request(OnboardingLink.finish, request)
            if answer?.closesWindow == true {
                self?.dismissWindow(.permissions)
            }
        }
    }

    /// The app's side: reads the access granted meanwhile, finishes, and says whether the window closes.
    func completeFinish(_ request: OnboardingLink.Finish) -> OnboardingLink.Answer {
        permissions.refreshPermissionsState()
        if let outcome = request.outcome {
            completeOnboarding(outcome: outcome.choices)
        } else {
            completeFirstLaunchSetup()
        }
        return OnboardingLink.Answer(closesWindow: permissions.permissionsState != .missing || ReducedModeController.isChosen)
    }

    private func completeOnboarding(outcome: OnboardingOutcome) {
        let hasSeenOnboarding = Defaults.bool(forKey: .hasSeenOnboarding)
        settings.general.simpleMode = OnboardingOutcome.simpleMode(
            current: settings.general.simpleMode,
            hasSeenOnboarding: hasSeenOnboarding
        )
        navigationState.settingsNavigationIdentifier = OnboardingOutcome.landingPage(
            current: navigationState.settingsNavigationIdentifier,
            hasSeenOnboarding: hasSeenOnboarding
        )

        if Constants.supportsSparkleUpdates {
            Defaults.set(true, forKey: .hasSeenUpdateConsent)
            updatesManager.automaticUpdates = outcome.automaticUpdates
            startUpdaterIfNeeded()
        }

        Defaults.set(true, forKey: .hasSeenOnboarding)
        Defaults.set(Constants.currentOnboardingVersion, forKey: .onboardingVersion)
        permissions.refreshPermissionsState()
        completeFirstLaunchSetup()
    }
}
