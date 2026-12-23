//
//  AutomationOverviewSections.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawModuleKit
import ThawUI

/// What the saved module rules say, reread when the page shows, a module switches or Thaw comes back
/// to the front, since the modules save their rules in their own apps.
struct AutomationModuleRules: Equatable {
    var triggers = SavedTriggers.Reading.none
    var scripts: HookConfiguration?

    static func read(
        triggersDefaults: UserDefaults? = .triggersModule,
        scriptsDefaults: UserDefaults? = .scriptsModule
    ) -> Self {
        Self(
            triggers: SavedTriggers.read(moduleDefaults: triggersDefaults),
            scripts: scriptsDefaults?.data(forKey: SavedScripts.configurationKey)
                .flatMap { try? JSONDecoder().decode(HookConfiguration.self, from: $0) }
        )
    }
}

extension UserDefaults {
    /// The Triggers module's defaults for this Thaw, or nil without a bundle ID.
    static var triggersModule: UserDefaults? {
        Bundle.main.bundleIdentifier.flatMap { UserDefaults(suiteName: SavedTriggers.domain(hostBundleIdentifier: $0)) }
    }
}

/// The top of the Modules page: the rules that make Thaw act on its own, each opening where it is
/// set, and what Thaw did on its own since it started.
struct AutomationOverviewSections: View {
    @Environment(AppState.self) private var appState
    @Bindable var moduleHost: ModuleHost
    @Bindable var profiles: ProfilesFeature
    /// The grid layout shows the sections as cards, the list as form sections.
    let asCards: Bool
    let log: AutomationLog
    private let readModuleRules: () -> AutomationModuleRules
    @State private var moduleRules: AutomationModuleRules

    init(
        moduleHost: ModuleHost,
        profiles: ProfilesFeature,
        asCards: Bool = false,
        log: AutomationLog = .shared,
        readModuleRules: @escaping () -> AutomationModuleRules = { .read() }
    ) {
        self.moduleHost = moduleHost
        self.profiles = profiles
        self.asCards = asCards
        self.log = log
        self.readModuleRules = readModuleRules
        _moduleRules = State(initialValue: readModuleRules())
    }

    private var inputs: AutomationOverview.Inputs {
        let visibility = appState.settings.visibility
        // Bumped when an item's icon-change switch flips, which Defaults doesn't announce.
        _ = MenuBarItemSwitchRevision.shared.value
        return AutomationOverview.Inputs(
            profilesOn: profiles.isOn,
            profiles: appState.profileManager.profiles,
            activation: appState.profileManager.activationState,
            zenWhileSharingScreen: visibility.autoZenWhileSharingScreen,
            zenWhileRecording: visibility.zenModeWhileRecording,
            zenCause: appState.menuBarManager.automaticZenRequests.cause,
            triggersOn: moduleHost.isEnabled(.triggers),
            triggers: moduleRules.triggers,
            iconChangeItems: MenuBarItemAlertReveals.identifiers().count,
            scriptsOn: moduleHost.isEnabled(.scripts),
            scripts: moduleRules.scripts
        )
    }

    private var rules: [AutomationOverview.Rule] {
        // Until the modules are read, a module's rules would show as missing.
        moduleHost.awaitsModules ? [] : AutomationOverview.rules(inputs)
    }

    var body: some View {
        Group {
            if asCards {
                VStack(alignment: .leading, spacing: ThawSpacing.gutter) {
                    OverviewCard(title: "What runs on its own") { rulesContent }
                    if !log.events.isEmpty {
                        OverviewCard(title: "Recently") { recentContent }
                    }
                }
            } else {
                ThawSection("What runs on its own") { rulesContent }
                if !log.events.isEmpty {
                    ThawSection("Recently") { recentContent }
                }
            }
        }
        .thawAnimation(ThawMotion.settle, value: rules)
        .thawAnimation(ThawMotion.settle, value: log.events)
        .onChange(of: moduleHost.enabledIdentifiers) { reread() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in reread() }
    }

    private func reread() {
        let read = readModuleRules()
        if read != moduleRules {
            moduleRules = read
        }
    }

    @ViewBuilder
    private var rulesContent: some View {
        if moduleHost.awaitsModules {
            Text("Checking the modules…")
                .font(ThawType.detail)
                .foregroundStyle(ThawInk.supporting)
                .settingsSearchAnchor("modules.automation")
        } else if rules.isEmpty {
            Text("Nothing runs on its own yet.")
                .font(ThawType.detail)
                .foregroundStyle(ThawInk.supporting)
                .settingsSearchAnchor("modules.automation")
        } else {
            AutomationColumnTitles()
                .settingsSearchAnchor("modules.automation")
            ForEach(rules) { rule in
                AutomationRuleRow(rule: rule) { open(rule.editor) }
            }
        }
    }

    private var recentContent: some View {
        ForEach(log.events) { event in
            AutomationEventRow(event: event)
        }
    }

    private func open(_ editor: AutomationOverview.Editor) {
        let navigationState = appState.navigationState
        switch editor {
        case let .profile(id):
            navigationState.requestedProfileID = id
            SettingsSearchNavigation.selectSidebarPane(.profiles, navigationState: navigationState)
        case let .setting(id):
            SettingsSearchNavigation.showSetting(id, navigationState: navigationState)
        case let .module(module):
            Task { await moduleHost.openWindow(of: module) }
        }
    }
}

/// The grid layout's card around a section, like the module cards under it.
private struct OverviewCard<Content: View>: View {
    let title: LocalizedStringResource
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.inset) {
            Text(title)
                .font(ThawType.heading)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: ThawSpacing.base) {
                content
            }
        }
        .padding(ThawSpacing.gutter)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quinary, in: RoundedRectangle(cornerRadius: ThawRadius.card, style: .continuous))
    }
}

/// The two columns' names. Each row reads both parts to VoiceOver, so these stay out of its way.
private struct AutomationColumnTitles: View {
    var body: some View {
        HStack {
            Text("When")
            Spacer(minLength: ThawSpacing.base)
            Text("\(Constants.displayName) will")
        }
        .font(ThawType.caption)
        .foregroundStyle(ThawInk.supporting)
        .accessibilityHidden(true)
    }
}

private struct AutomationRuleRow: View {
    let rule: AutomationOverview.Rule
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: ThawSpacing.base) {
                    mark
                    Text(rule.when.text)
                    Spacer(minLength: ThawSpacing.base)
                    Text(rule.action.text)
                        .foregroundStyle(ThawInk.supporting)
                        .multilineTextAlignment(.trailing)
                    chevron
                }
                // At large text sizes the action goes under its trigger.
                HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.base) {
                    mark
                    VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                        Text(rule.when.text)
                        Text(rule.action.text)
                            .foregroundStyle(ThawInk.supporting)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: ThawSpacing.base)
                    chevron
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(rule.isInEffect ? Text("In effect") : Text(verbatim: ""))
        .accessibilityHint(Text(rule.editor.hint))
        .help(Text(rule.editor.hint))
    }

    /// Marks a rule whose result is on now, as the Profiles page marks the rule that applied.
    private var mark: some View {
        Image(systemName: "checkmark")
            .font(ThawType.detail.weight(.semibold))
            .foregroundStyle(.tint)
            .opacity(rule.isInEffect ? 1 : 0)
            .accessibilityHidden(true)
    }

    private var chevron: some View {
        Image(systemName: rule.editor.opensModule ? "arrow.up.forward.app" : "chevron.forward")
            .font(ThawType.caption)
            .foregroundStyle(ThawInk.supporting)
            .accessibilityHidden(true)
    }
}

private struct AutomationEventRow: View {
    let event: AutomationEvent

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.row) {
            Text(event.date, format: .dateTime.hour().minute())
                .font(ThawType.detail.monospacedDigit())
                .foregroundStyle(ThawInk.supporting)
            VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                Text(event.kind.done)
                Text(event.kind.because)
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Text

extension AutomationOverview.When {
    var text: LocalizedStringResource {
        switch self {
        case .focusOn: "Your current Focus is on"
        case let .space(name?): "You switch to \(name)"
        case .space(nil): "You switch to its Space"
        case let .display(name?): "\(name) is the active display"
        case .display(nil): "Its display is the active display"
        case .anyProfileBecomesActive: "Any profile becomes active"
        case let .profileBecomesActive(name): "\(name) becomes active"
        case .screenShared: "You share or mirror your screen"
        case .cameraOrMicrophone: "The camera or microphone turns on"
        case let .appRuns(name): "\(name) runs"
        case .iconChanges: "A chosen item's icon changes"
        case .savedTriggers: "Triggers"
        }
    }
}

extension AutomationOverview.Action {
    var text: LocalizedStringResource {
        switch self {
        case let .applyProfile(name): "Apply \(name)"
        case let .runScripts(count): "Run ^[\(count) script](inflect: true)"
        case .turnOnZenMode: "Turn on Zen Mode"
        case let .showItems(names): "Show \(AutomationSummary.list(names))"
        case .showChangedItem: "Show that item"
        case .cannotRead: "Couldn't read your triggers"
        }
    }
}

extension AutomationOverview.Editor {
    var opensModule: Bool {
        if case .module = self { true } else { false }
    }

    var hint: LocalizedStringResource {
        switch self {
        case .profile: "Opens the profile in Profiles"
        case .setting: "Shows the setting"
        case .module(.triggers): "Opens the Triggers module"
        case .module(.scripts): "Opens the Scripts module"
        case .module(.widgets): "Opens the Widgets module"
        }
    }
}

extension AutomationEvent.Kind {
    var done: LocalizedStringResource {
        switch self {
        case let .appliedProfile(name, _): "Applied \(name)"
        case .zenModeOn: "Turned on Zen Mode"
        case .zenModeOff: "Turned off Zen Mode"
        case let .showedItems(count, _): "Showed ^[\(count) item](inflect: true)"
        }
    }

    var because: LocalizedStringResource {
        switch self {
        case .appliedProfile(_, .focus): "Your Focus turned on"
        case let .appliedProfile(_, .space(name?)): "You switched to \(name)"
        case .appliedProfile(_, .space(nil)): "You switched Spaces"
        case let .appliedProfile(_, .display(name?)): "\(name) became the active display"
        case .appliedProfile(_, .display(nil)): "The active display changed"
        case let .zenModeOn(cause): cause.started
        case let .zenModeOff(cause): cause.ended
        case let .showedItems(_, app): "\(app) is running"
        }
    }
}

private extension ZenModeCause {
    var started: LocalizedStringResource {
        switch self {
        case .turnedOnByYou: "You turned it on"
        case .screenShared: "You shared your screen"
        case .screenMirrored: "You mirrored your screen"
        case .camera: "The camera turned on"
        case .microphone: "The microphone turned on"
        case .cameraAndMicrophone: "The camera and microphone turned on"
        }
    }

    var ended: LocalizedStringResource {
        switch self {
        case .turnedOnByYou: "You turned it off"
        case .screenShared: "Screen sharing stopped"
        case .screenMirrored: "Mirroring stopped"
        case .camera: "The camera turned off"
        case .microphone: "The microphone turned off"
        case .cameraAndMicrophone: "The camera and microphone turned off"
        }
    }
}
