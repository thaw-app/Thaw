//
//  AutomationOverview.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import ThawModuleKit

/// The rules that make Thaw act on its own, as the Modules page lists them: only the ones that are
/// switched on and would run, each with what sets it off and what Thaw does then.
nonisolated enum AutomationOverview {
    /// What the rules are read from: the saved settings and modules, and the app's live state.
    struct Inputs {
        var profilesOn = false
        var profiles: [ProfileMetadata] = []
        var activation = ProfileActivationState()
        var zenWhileSharingScreen = false
        var zenWhileRecording = false
        /// Why Zen Mode is on now, if it is.
        var zenCause: ZenModeCause?
        var triggersOn = false
        var triggers = SavedTriggers.Reading.none
        /// How many items show when their icon changes.
        var iconChangeItems = 0
        var scriptsOn = false
        var scripts: HookConfiguration?
    }

    /// What sets a rule off.
    enum When: Equatable {
        /// Thaw only learns a Focus filter's profile while its Focus is on.
        case focusOn
        case space(name: String?)
        case display(name: String?)
        case anyProfileBecomesActive
        case profileBecomesActive(name: String)
        case screenShared
        case cameraOrMicrophone
        case appRuns(name: String)
        case iconChanges
        /// The Triggers module's saved rules, when they can't be read.
        case savedTriggers
    }

    /// What Thaw does then.
    enum Action: Equatable {
        case applyProfile(name: String)
        case runScripts(count: Int)
        case turnOnZenMode
        case showItems(names: [String])
        case showChangedItem
        case cannotRead
    }

    /// Where the rule is set.
    enum Editor: Equatable {
        /// The Profiles page with this profile picked.
        case profile(UUID)
        /// A settings row, by its search entry.
        case setting(String)
        /// The module's own window.
        case module(ModuleIdentifier)
    }

    struct Rule: Equatable, Identifiable {
        let id: String
        let when: When
        let action: Action
        let editor: Editor
        /// Whether the rule holds what is on now, such as the active profile or Zen Mode.
        var isInEffect = false
    }

    /// Profiles in the order their rules win, then scripts, Zen Mode and triggers.
    static func rules(_ inputs: Inputs) -> [Rule] {
        profileRules(inputs) + scriptRules(inputs) + zenRules(inputs) + triggerRules(inputs)
    }

    private static func profileRules(_ inputs: Inputs) -> [Rule] {
        guard inputs.profilesOn else { return [] }
        let source = inputs.activation.activation.map { (profileID: $0.profileID, source: $0.source) }
        func applies(_ profile: ProfileMetadata, by ruleSource: ProfileActivation.Source) -> Bool {
            source?.profileID == profile.id && source?.source == ruleSource
        }
        var rules = [Rule]()
        if let focused = inputs.profiles.first(where: { $0.id == inputs.activation.focusProfileID }) {
            rules.append(Rule(
                id: "focus",
                when: .focusOn,
                action: .applyProfile(name: focused.name),
                editor: .profile(focused.id),
                isInEffect: applies(focused, by: .focus)
            ))
        }
        for profile in inputs.profiles {
            guard let key = profile.associatedSpaceKey else { continue }
            rules.append(Rule(
                id: "space.\(profile.id)",
                when: .space(name: profile.associatedSpaceName),
                action: .applyProfile(name: profile.name),
                editor: .profile(profile.id),
                isInEffect: applies(profile, by: .space(key: key))
            ))
        }
        for profile in inputs.profiles {
            guard let uuid = profile.associatedDisplayUUID else { continue }
            rules.append(Rule(
                id: "display.\(profile.id)",
                when: .display(name: profile.associatedDisplayName),
                action: .applyProfile(name: profile.name),
                editor: .profile(profile.id),
                isInEffect: applies(profile, by: .display(uuid: uuid))
            ))
        }
        return rules
    }

    /// Scripts run on profile switches, so none run while Profiles is off.
    private static func scriptRules(_ inputs: Inputs) -> [Rule] {
        guard inputs.scriptsOn, inputs.profilesOn, let scripts = inputs.scripts else { return [] }
        func count(_ hooks: HookScript?...) -> Int {
            hooks.compactMap(\.self).filter(\.isEnabled).count
        }
        var rules = [Rule]()
        let global = count(scripts.globalPreHook, scripts.globalPostHook)
        if global > 0 {
            rules.append(Rule(id: "scripts.all", when: .anyProfileBecomesActive, action: .runScripts(count: global), editor: .module(.scripts)))
        }
        for profile in inputs.profiles {
            let hooks = scripts.profileHooks[profile.id]
            let own = count(hooks?.preHook, hooks?.postHook)
            guard own > 0 else { continue }
            rules.append(Rule(
                id: "scripts.\(profile.id)",
                when: .profileBecomesActive(name: profile.name),
                action: .runScripts(count: own),
                editor: .module(.scripts)
            ))
        }
        return rules
    }

    private static func zenRules(_ inputs: Inputs) -> [Rule] {
        var rules = [Rule]()
        if inputs.zenWhileSharingScreen {
            rules.append(Rule(
                id: "zen.sharing",
                when: .screenShared,
                action: .turnOnZenMode,
                editor: .setting("advanced.autoZenWhileSharingScreen"),
                isInEffect: inputs.zenCause.map { [.screenShared, .screenMirrored].contains($0) } ?? false
            ))
        }
        if inputs.zenWhileRecording {
            rules.append(Rule(
                id: "zen.recording",
                when: .cameraOrMicrophone,
                action: .turnOnZenMode,
                editor: .setting("lab.zenModeWhileRecording"),
                isInEffect: inputs.zenCause.map { [.camera, .microphone, .cameraAndMicrophone].contains($0) } ?? false
            ))
        }
        return rules
    }

    /// Icon changes are one of the triggers, so they stop with the module too.
    private static func triggerRules(_ inputs: Inputs) -> [Rule] {
        guard inputs.triggersOn else { return [] }
        var rules = [Rule]()
        switch inputs.triggers {
        case .none:
            break
        case .unreadable:
            rules.append(Rule(id: "triggers.unreadable", when: .savedTriggers, action: .cannotRead, editor: .module(.triggers)))
        case let .rules(saved):
            for (index, rule) in saved.enumerated() where rule.isEnabled && !rule.targets.isEmpty {
                rules.append(Rule(
                    id: "trigger.\(index)",
                    when: .appRuns(name: rule.appName),
                    action: .showItems(names: rule.targets.map(\.name)),
                    editor: .module(.triggers)
                ))
            }
        }
        if inputs.iconChangeItems > 0 {
            rules.append(Rule(
                id: "iconChanges",
                when: .iconChanges,
                action: .showChangedItem,
                editor: .setting("automation.menuBarItemAlertReveals")
            ))
        }
        return rules
    }
}
