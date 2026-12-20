//
//  TroubleshootingSymptomsSection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// Troubleshooting's first section: what someone sees go wrong. Choosing a symptom shows its read-only
/// checks in place of the list, then the page's existing actions that fit what they found.
struct TroubleshootingSymptomsSection: View {
    @Environment(AppState.self) private var appState
    @Environment(\.settingsSimpleMode) private var isSimpleMode
    var remote: SettingsRemote?
    /// The page's own repairs, which ask before they run.
    let restoreMissingItems: () -> Void
    let rebuildSavedLayout: () -> Void

    @State private var symptom: TroubleshootingSymptom?
    /// Nil while the checks run.
    @State private var outcome: Outcome?
    @State private var attempt = 0

    private enum Outcome {
        case checked([TroubleshootingCheck])
        case failed(String)
    }

    private struct Run: Equatable {
        var symptom: TroubleshootingSymptom?
        var attempt: Int
    }

    var body: some View {
        ThawSection {
            // On the heading, which the list and a symptom's checks share.
            Text("What's happening?")
                .settingsSearchAnchor("tools.symptoms")
        } content: {
            if let symptom {
                Group {
                    detail(symptom)
                }
                .onExitCommand(perform: showList)
            } else {
                list
            }
        } footer: {
            // Under the list, as every other card's explanation is; a symptom's checks say what they found.
            if symptom == nil {
                Text("Choose what you see and \(Constants.displayName) checks the likely causes. Checking changes nothing.")
            }
        }
        .thawAnimation(ThawMotion.settle, value: symptom)
        .task(id: Run(symptom: symptom, attempt: attempt)) {
            await check(symptom)
        }
    }

    // MARK: The list

    private var list: some View {
        ForEach(TroubleshootingSymptom.allCases) { symptom in
            Button {
                outcome = nil
                self.symptom = symptom
            } label: {
                HStack(spacing: ThawSpacing.base) {
                    Text(symptom.title)
                    Spacer(minLength: ThawSpacing.base)
                    Image(systemName: "chevron.forward")
                        .font(ThawType.caption)
                        .foregroundStyle(ThawInk.supporting)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: A symptom

    @ViewBuilder
    private func detail(_ symptom: TroubleshootingSymptom) -> some View {
        HStack(spacing: ThawSpacing.base) {
            Button(action: showList) {
                Image(systemName: "chevron.backward")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("All Symptoms")
            .help("All Symptoms")
            Text(symptom.title)
                .font(ThawType.body.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
        }

        switch outcome {
        case nil:
            HStack(spacing: ThawSpacing.base) {
                ProgressView()
                    .thawControlSize(.small)
                Text("Checking…")
                    .foregroundStyle(ThawInk.supporting)
            }
            .accessibilityElement(children: .combine)
        case let .failed(message):
            SettingsWarningPill(
                title: "The checks didn't run",
                message: "\(message)",
                systemImage: "exclamationmark.triangle.fill",
                tint: .orange,
                actionTitle: "Try Again",
                action: {
                    outcome = nil
                    attempt += 1
                }
            )
        case let .checked(checks):
            ForEach(checks) { TroubleshootingCheckRow(check: $0) }
            if checks.allSatisfy(\.isOK) {
                Text("None of these checks found a cause.")
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
            }
            actions(for: symptom, checks: checks)
        }
    }

    private func actions(for symptom: TroubleshootingSymptom, checks: [TroubleshootingCheck]) -> some View {
        let turnedOff = SettingsSidebarPanes.panesTurnedOff(
            isEnabled: appState.moduleHost.isEnabled,
            profilesOn: appState.profilesFeature.isOn,
            simpleMode: isSimpleMode
        )
        return HStack(spacing: ThawSpacing.base) {
            ForEach(TroubleshootingChecks.actions(for: symptom, checks: checks, turnedOff: turnedOff), id: \.self) { action in
                Button(action.title) { perform(action, checks: checks) }
                    .buttonStyle(.settingsGlass)
            }
            Spacer(minLength: 0)
        }
    }

    private func showList() {
        symptom = nil
    }

    private func perform(_ action: TroubleshootingAction, checks: [TroubleshootingCheck]) {
        switch action {
        case .restoreMissingItems:
            restoreMissingItems()
        case .rebuildSavedLayout:
            rebuildSavedLayout()
        case .menuBarSystemSettings:
            Constants.openMenuBarSystemSettings()
        case .layout, .general, .visibility, .thawBar, .appearance, .profiles:
            if let page = action.page {
                SettingsSearchNavigation.selectSidebarPane(page, navigationState: appState.navigationState)
                if let selection = TroubleshootingChecks.selection(for: action, checks: checks) {
                    appState.navigationState.requestedSettingsSelection = selection
                }
            }
        }
    }

    /// Reads the facts and runs the symptom's checks. Going back, or to another symptom, drops an answer still on its way.
    private func check(_ symptom: TroubleshootingSymptom?) async {
        guard let symptom else { return }
        do {
            let facts = try await TroubleshootingFacts.read(appState, remote: remote)
            guard !Task.isCancelled else { return }
            outcome = .checked(TroubleshootingChecks.checks(for: symptom, facts: facts))
            AccessibilityAnnouncements.post(String(localized: "Checks finished."))
        } catch {
            guard !Task.isCancelled else { return }
            outcome = .failed(error.localizedDescription)
        }
    }
}

/// One check's finding. The symbol carries the state for VoiceOver too, so it is read before the sentence.
private struct TroubleshootingCheckRow: View {
    let check: TroubleshootingCheck

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.base) {
            Image(systemName: check.isOK ? "checkmark.circle" : "exclamationmark.circle")
                .foregroundStyle(check.isOK ? Color.green : Color.orange)
                .accessibilityLabel(check.isOK ? Text("Passed") : Text("Needs a look"))
            VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                Text(check.sentence)
                    .fixedSize(horizontal: false, vertical: true)
                if let detail = check.detail {
                    Text(detail)
                        .font(ThawType.footnote)
                        .foregroundStyle(ThawInk.supporting)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
