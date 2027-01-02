//
//  HidingMethodSection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import MenuBarModel
import SwiftUI
import ThawUI

/// How items are hidden. The method is a choice only where macOS still allows Full.
///
/// Native rewrites another app's settings, so it stays opt-in.
struct HidingMethodSection: View {
    @Bindable var settings: LayoutSettings
    var isFullAvailable = HidingMethod.isFullAvailable
    @Environment(AppState.self) private var appState
    /// The method cannot change mid-edit: the edit and its overflow hold belong to Native hiding.
    @Environment(\.layoutEditPhase) private var editPhase
    @State private var confirmsSetAside = false
    @State private var setAsideError: String?
    @State private var canWriteSwitches = false

    private var experiment: NativeAppHidingExperiment {
        appState.menuBarManager.nativeAppHidingExperiment
    }

    private var method: HidingMethod {
        HidingMethod(nativeAppHidingEnabled: settings.enableNativeAppHiding)
    }

    private var methodBinding: Binding<HidingMethod> {
        Binding(
            get: { method },
            set: { newValue in
                guard NativeHidingStart.allowsMethodChange(journalNeedsAttention: experiment.journalNeedsAttention) else {
                    return
                }
                // The Apple-items switch follows: off under Native, on under Standard.
                settings.enableNativeAppHiding = newValue.usesNativeAppHiding
            }
        )
    }

    var body: some View {
        ThawSection {
            Text("Hiding")
        } content: {
            if isFullAvailable {
                methodPicker
                    .disabled(editPhase == .editing)
            } else {
                failedStart
            }

            Toggle("Move items that don’t fit into Hidden", isOn: $settings.enableMenuBarItemOverflow)
                .settingsSearchAnchor("advanced.enableMenuBarItemOverflow")
                .annotation(
                    "When the menu bar is full, move the Visible items that don’t fit into Hidden and open them from the \(Constants.displayName) Bar.",
                    more: "Leave this off if you prefer macOS’s » button: macOS keeps the items that don’t fit there, and your layout stays exactly as you arranged it."
                )
                .fullModeOnly()

            overrideIndicatorToggle

            if isFullAvailable {
                PlatformLimitationsNotice()
            }

            if experiment.journalNeedsAttention {
                unreadableRecordNotice
            } else if experiment.previousSessionRecoveryFailed {
                PreviousSessionRecoveryNotice()
            }
        }
        .onAppear(perform: refreshSwitchAccess)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshSwitchAccess()
        }
    }

    private var methodPicker: some View {
        ThawPillPicker("Hiding method", selection: methodBinding, values: HidingMethod.allCases, title: \.localized)
            .settingsSearchAnchor("advanced.enableNativeAppHiding")
            .disabled(!NativeHidingStart.allowsMethodChange(journalNeedsAttention: experiment.journalNeedsAttention))
            .annotation {
                VStack(alignment: .leading, spacing: ThawSpacing.tight) {
                    Text(method.explanation)
                    if experiment.journalNeedsAttention {
                        Text("The hiding method can change again once the unreadable record is set aside.")
                            .foregroundStyle(.orange)
                    }
                    if method == .native {
                        nativeStatus
                    } else if let notice = experiment.failedStartNotice {
                        Text(notice)
                            .foregroundStyle(.orange)
                    }
                }
            }
    }

    /// Probed when the section appears and when the app comes forward, not as the state's initial
    /// value: that expression runs on every init of the view, and without the grant each probe is a
    /// refused open. Coming back with the grant also retries a restore that could not write.
    private func refreshSwitchAccess() {
        updateSwitchAccess(asking: false) { _ in /* The state is all this is for. */ }
    }

    /// The file's grant is the app's, so the settings process has the app look and show the panel.
    private func updateSwitchAccess(asking: Bool, then: @escaping @MainActor (Bool) -> Void) {
        guard let remote = appState.layoutRemote else {
            canWriteSwitches = Self.switchAccess(asking: asking)
            return then(canWriteSwitches)
        }
        if asking {
            LayoutRemote.yieldActivation()
        }
        Task {
            guard let hasAccess = try? await remote.perform(.switchAccess(asking: asking)).hasSwitchAccess else { return }
            canWriteSwitches = hasAccess
            then(hasAccess)
        }
    }

    static func switchAccess(asking: Bool) -> Bool {
        if asking {
            _ = PickedFileAccess.overrideIndicatorSwitches.requestAccessViaOpenPanel()
        }
        let hasAccess = OverrideIndicatorQuiet.canWriteSwitches()
        if hasAccess {
            OverrideIndicatorQuieter.standard.retryPendingRestore()
        }
        return hasAccess
    }

    private var hidesOverrideIndicator: Binding<Bool> {
        Binding(
            get: { appState.mirroredLayout?.conditions.hidesOverrideIndicator ?? settings.hideOverrideIndicator },
            set: { isOn in
                if let remote = appState.layoutRemote {
                    remote.send(.page(.hideOverrideIndicator(isOn)))
                } else {
                    settings.chooseHideOverrideIndicator(isOn)
                }
            }
        )
    }

    private func setRecordAside() {
        guard let remote = appState.layoutRemote else {
            do {
                try experiment.setAsideUnreadableRecord()
            } catch {
                setAsideError = error.localizedDescription
            }
            return
        }
        Task {
            do {
                _ = try await remote.perform(.setAsideUnreadableRecord)
            } catch {
                setAsideError = error.localizedDescription
            }
        }
    }

    /// The indicator is a Live Activity while any app with Live Activities on uses the override, and a
    /// Live Activity cannot be hidden. With every app's switch off it is an icon that can, and it goes
    /// to Always Hidden. Only this indicator's Live Activity is touched; deliveries, timers and the
    /// rest stay on the menu bar. The switches live in a file macOS lets Thaw write once the user
    /// picks it in an open panel, or with Full Disk Access.
    @ViewBuilder
    private var overrideIndicatorToggle: some View {
        Toggle(
            "Hide the System & App Protection Override indicator",
            isOn: hidesOverrideIndicator
        )
        .settingsSearchAnchor("advanced.hideOverrideIndicator")
        .disabled(!canWriteSwitches && !hidesOverrideIndicator.wrappedValue)
        .annotation("While this is on, the Live Activities setting under System & App Protection Override stays off for every app, and stays off if you turn it on for one: \(Constants.displayName) switches it off again at once, for apps that open later too. The indicator is left as a small icon, kept in Always Hidden. Only this indicator is affected; other Live Activities, such as deliveries and timers, still show on the menu bar. Turning this off puts the settings back as you had them.")
        if !canWriteSwitches {
            SettingsWarningPill(
                title: "Access to one file needed",
                message: "macOS keeps those switches in one protected file. In the file window that opens, choose “com.apple.universalaccess.plist”, and \(Constants.displayName) gets access to it alone. Full Disk Access works too, and also covers command-line tools that hold the override.",
                tint: .orange,
                actionTitle: "Choose File…"
            ) {
                // The one file first. Full Disk Access is for a pick that was declined or did not unlock writing.
                updateSwitchAccess(asking: true) { hasAccess in
                    if !hasAccess, let url = OverrideIndicatorQuiet.fullDiskAccessSettingsURL {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }

    /// Without Full there is no method to choose. A failed start keeps Native on, so only this says it isn't running.
    @ViewBuilder
    private var failedStart: some View {
        if let fallbackReason {
            Text("Native didn't start: \(fallbackReason) Quit and reopen \(Constants.displayName) to try again.")
                .foregroundStyle(.orange)
        }
    }

    /// Asks before setting the unreadable record aside, because the apps it
    /// lists stay switched off and Thaw can no longer tell which ones it hid.
    @ViewBuilder
    private var unreadableRecordNotice: some View {
        SettingsWarningPill(
            title: "Can't read the record of hidden apps",
            message: "\(Constants.displayName) keeps a record of the apps it switches off in System Settings \(Constants.menuArrow) Menu Bar, and that record can't be read. Until you set it aside, \(Constants.displayName) won't show or hide apps that way.",
            tint: .orange,
            actionTitle: "Set Aside…"
        ) {
            setAsideError = nil
            confirmsSetAside = true
        }
        .alert("Set aside the unreadable record?", isPresented: $confirmsSetAside) {
            Button("Set Aside", action: setRecordAside)
            Button("Cancel", role: .cancel) {
                // Closing the alert is all Cancel does; the record stays where it is.
            }
        } message: {
            Text("\(Constants.displayName) keeps the file under a new name and starts a new record. Apps it hid before stay switched off, and you can choose which ones to show afterwards.")
        }
        if let setAsideError {
            Text(setAsideError)
                .foregroundStyle(.orange)
        }
    }

    /// Why this session fell back to Standard, when it did.
    @ViewBuilder
    private var nativeStatus: some View {
        if let fallbackReason {
            Text("Using Full for now: \(fallbackReason) Choose Full and then Native to try again.")
                .foregroundStyle(.orange)
        }
    }

    /// Why Native isn't running while it stays chosen, or nil when it is.
    private var fallbackReason: String? {
        NativeHidingStart.fallbackReason(
            nativeChosen: settings.enableNativeAppHiding,
            isActive: experiment.isActive,
            journalNeedsAttention: experiment.journalNeedsAttention,
            lastError: experiment.lastError
        )
    }
}

/// Sends the person to Troubleshooting when apps hidden in an earlier session couldn't be shown again.
struct PreviousSessionRecoveryNotice: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        SettingsWarningPill(
            title: "Some apps may still be hidden",
            message: "Some apps hidden in a previous session couldn't be restored. Open Troubleshooting to review their recovery records.",
            tint: .orange,
            actionTitle: "Open Troubleshooting"
        ) {
            appState.navigationState.settingsNavigationIdentifier = .tools
        }
    }
}
