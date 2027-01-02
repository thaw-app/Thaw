//
//  OnboardingDoneView.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The last onboarding page: how to hide and show items, and the settings worth choosing on day one.
/// Launch at Login and the shortcut apply at once, as in Settings; the update choice waits for onFinish.
struct OnboardingDoneView: View {
    @Environment(AppState.self) private var appState
    /// Previews pass one that never reaches ServiceManagement.
    var launchAtLogin: LaunchAtLoginSetting?
    let onFinish: (OnboardingOutcome) -> Void

    /// The choice made here, or nil while the picker shows the one it started with.
    @State private var chosenUpdates: AutomaticUpdates?
    /// Read once, since finishing sets it while the page still shows.
    @State private var hasSeenOnboarding = Defaults.bool(forKey: .hasSeenOnboarding)

    private var automaticUpdates: AutomaticUpdates {
        chosenUpdates ?? OnboardingOutcome.startingUpdates(
            current: appState.updatesManager.automaticUpdates,
            hasChosen: Defaults.bool(forKey: .hasSeenUpdateConsent)
        )
    }

    var body: some View {
        OnboardingPage {
            VStack(spacing: 0) {
                content
            }
        } footer: {
            Spacer()
            OnboardingContinueButton(title: hasSeenOnboarding ? "Open \(Constants.displayName)" : "Open Layout", action: finish)
        }
    }

    @ViewBuilder
    private var content: some View {
        Text("\(Constants.displayName) is in your menu bar")
            .font(ThawType.display)
            .multilineTextAlignment(.center)

        howItWorks
            .padding(.top, ThawSpacing.gutter)

        choices
            .padding(.top, ThawSpacing.section)

        if let whatOpensNext {
            Text(whatOpensNext)
                .font(ThawType.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 420)
                .padding(.top, ThawSpacing.gutter)
        }
    }

    /// Nothing for a replay outside Simple Mode, which stays as it is.
    private var whatOpensNext: LocalizedStringResource? {
        if !hasSeenOnboarding {
            "Layout opens next, where you can hide your first item. For everything else, click All Settings in its toolbar."
        } else if appState.settings.general.simpleMode {
            "Settings opens next in Simple Mode. For everything else, click All Settings in its toolbar."
        } else {
            nil
        }
    }

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.base) {
            step("hand.draw", SimpleModeHowItWorks.hide)
            step("cursorarrow.click", SimpleModeHowItWorks.show(settings: appState.settings))
        }
        .frame(maxWidth: 440, alignment: .leading)
    }

    private func step(_ symbol: String, _ text: String) -> some View {
        Label {
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(ThawInk.supporting)
        }
        .font(ThawType.body)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.row) {
            LaunchAtLoginRow(setting: launchAtLogin)
                .toggleStyle(.checkbox)
            if let hotkey = appState.settings.hotkeys.hotkey(withAction: .toggleHiddenSection) {
                HotkeyRecorder(hotkey: hotkey) {
                    Text("Shortcut to show and hide")
                }
                // Outside a Form nothing caps its height, and its symbol grows to fill the page.
                .fixedSize(horizontal: false, vertical: true)
                .shortcutNotice(for: hotkey)
            }
            if Constants.supportsSparkleUpdates {
                ThawPicker("Automatic updates", selection: Binding(get: { automaticUpdates }, set: { chosenUpdates = $0 })) {
                    ForEach(AutomaticUpdates.allCases) { mode in
                        Text(mode.localized).tag(mode)
                    }
                }
            }
        }
        .padding(ThawSpacing.gutter)
        .frame(maxWidth: 440, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func finish() {
        onFinish(OnboardingOutcome(automaticUpdates: automaticUpdates))
    }
}

#if DEBUG
    #Preview("How to use") {
        OnboardingDoneView(launchAtLogin: OnboardingPreview.launchAtLogin()) { _ in /* Preview only. */ }
            .environment(OnboardingPreview.appState())
            .onboardingPreviewFrame()
    }
#endif
