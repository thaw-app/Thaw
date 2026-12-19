//
//  AutomationOverviewTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw
import ThawModuleKit

@MainActor
@Suite("What runs on its own")
struct AutomationOverviewTests {
    private typealias Rule = AutomationOverview.Rule

    private static let office = UUID()
    private static let work = UUID()

    private static var profiles: [ProfileMetadata] {
        [
            ProfileMetadata(id: office, name: "Office", createdAt: .now, modifiedAt: .now, associatedDisplayUUID: "STUDIO", associatedDisplayName: "Studio Display"),
            ProfileMetadata(id: work, name: "Work", createdAt: .now, modifiedAt: .now, associatedSpaceKey: "space-2", associatedSpaceName: "Desktop 2"),
            ProfileMetadata(id: UUID(), name: "Plain", createdAt: .now, modifiedAt: .now),
        ]
    }

    private static func script(_ isEnabled: Bool) -> HookScript {
        HookScript(path: "/tmp/run.sh", isEnabled: isEnabled)
    }

    private static func trigger(_ app: String, items: [String], isEnabled: Bool = true) -> SavedTriggers.Rule {
        SavedTriggers.Rule(appName: app, targets: items.map { .init(id: "test.\($0)", name: $0) }, isEnabled: isEnabled)
    }

    /// Every source switched on, with something saved in each.
    private static var everything: AutomationOverview.Inputs {
        AutomationOverview.Inputs(
            profilesOn: true,
            profiles: profiles,
            activation: ProfileActivationState(
                activation: ProfileActivation(profileID: office, source: .display(uuid: "STUDIO")),
                focusProfileID: work
            ),
            zenWhileSharingScreen: true,
            zenWhileRecording: true,
            zenCause: .microphone,
            triggersOn: true,
            triggers: .rules([
                trigger("Chat", items: ["Chat", "Calls"]),
                trigger("Mail", items: ["Mail"], isEnabled: false),
                trigger("Empty", items: []),
            ]),
            iconChangeItems: 2,
            scriptsOn: true,
            scripts: HookConfiguration(
                globalPreHook: script(true),
                globalPostHook: script(false),
                profileHooks: [work: ProfileAutomation(preHook: script(true), postHook: script(true))]
            )
        )
    }

    @Test("Each switched-on rule shows once, in the order they act, and only the ones that run")
    func everySource() {
        let rules = AutomationOverview.rules(Self.everything)
        #expect(rules.map(\.when) == [
            .focusOn,
            .space(name: "Desktop 2"),
            .display(name: "Studio Display"),
            .anyProfileBecomesActive,
            .profileBecomesActive(name: "Work"),
            .screenShared,
            .cameraOrMicrophone,
            .appRuns(name: "Chat"),
            .iconChanges,
        ])
        #expect(rules.map(\.action) == [
            .applyProfile(name: "Work"),
            .applyProfile(name: "Work"),
            .applyProfile(name: "Office"),
            .runScripts(count: 1),
            .runScripts(count: 2),
            .turnOnZenMode,
            .turnOnZenMode,
            .showItems(names: ["Chat", "Calls"]),
            .showChangedItem,
        ])
        #expect(Set(rules.map(\.id)).count == rules.count, "each row has its own identity")
    }

    @Test("A rule is in effect only when it is the reason for what is on now")
    func inEffect() {
        let inEffect = AutomationOverview.rules(Self.everything).filter(\.isInEffect).map(\.when)
        #expect(inEffect == [.display(name: "Studio Display"), .cameraOrMicrophone])

        var shared = Self.everything
        shared.zenCause = .screenMirrored
        shared.activation.activation = ProfileActivation(profileID: Self.office, source: .you)
        #expect(AutomationOverview.rules(shared).filter(\.isInEffect).map(\.when) == [.screenShared], "a profile you chose holds no rule")
    }

    @Test("Each row opens where its rule is set")
    func editors() {
        let editors = AutomationOverview.rules(Self.everything).map(\.editor)
        #expect(editors == [
            .profile(Self.work), .profile(Self.work), .profile(Self.office),
            .module(.scripts), .module(.scripts),
            .setting("advanced.autoZenWhileSharingScreen"), .setting("lab.zenModeWhileRecording"),
            .module(.triggers), .setting("automation.menuBarItemAlertReveals"),
        ])
        let anchored = SearchIndex.entries.map(\.id)
        for case let .setting(id) in editors {
            #expect(anchored.contains(id), "\(id) is a row search can show")
        }
    }

    @Test("Profiles off stops the profile rules and the scripts that run on a switch")
    func profilesOff() {
        var inputs = Self.everything
        inputs.profilesOn = false
        let rules = AutomationOverview.rules(inputs)
        #expect(!rules.contains { if case .applyProfile = $0.action { true } else { false } })
        #expect(!rules.contains { if case .runScripts = $0.action { true } else { false } })
        #expect(rules.contains { $0.when == .screenShared }, "Zen Mode doesn't need profiles")
    }

    @Test("A module that is off adds nothing, even with rules saved")
    func modulesOff() {
        var inputs = Self.everything
        inputs.triggersOn = false
        inputs.scriptsOn = false
        let rules = AutomationOverview.rules(inputs)
        #expect(!rules.contains { if case .module = $0.editor { true } else { false } })
        #expect(!rules.contains { $0.when == .iconChanges }, "icon changes are one of the triggers")
    }

    @Test("Nothing switched on lists nothing")
    func nothing() {
        #expect(AutomationOverview.rules(.init()).isEmpty)
        var focusLess = Self.everything
        focusLess.activation.focusProfileID = nil
        #expect(!AutomationOverview.rules(focusLess).contains { $0.when == .focusOn }, "a Focus only shows while it is on")
    }

    @Test("Triggers that can't be read show as one row that opens the module")
    func unreadableTriggers() {
        var inputs = AutomationOverview.Inputs()
        inputs.triggersOn = true
        inputs.triggers = .unreadable
        #expect(AutomationOverview.rules(inputs) == [
            Rule(id: "triggers.unreadable", when: .savedTriggers, action: .cannotRead, editor: .module(.triggers)),
        ])
    }

    @Test("The modules' rules are read from their own saved settings")
    func moduleRules() throws {
        let suites = ScratchSuites(prefix: "AutomationOverviewTests")
        let triggers = try #require(suites.make())
        let scripts = try #require(suites.make())
        #expect(AutomationModuleRules.read(triggersDefaults: triggers, scriptsDefaults: scripts) == AutomationModuleRules())

        let configuration = HookConfiguration(globalPreHook: Self.script(true))
        scripts.set(try JSONEncoder().encode(configuration), forKey: SavedScripts.configurationKey)
        triggers.set(Data("{}".utf8), forKey: SavedTriggers.rulesKey)
        let read = AutomationModuleRules.read(triggersDefaults: triggers, scriptsDefaults: scripts)
        #expect(read == AutomationModuleRules(triggers: .unreadable, scripts: configuration))
    }

    @Test("The rows read as plain sentences")
    func text() {
        func english(_ resource: LocalizedStringResource) -> String {
            var resource = resource
            resource.locale = Locale(identifier: "en")
            // As Text does, which also inflects the counts.
            return String(AttributedString(localized: resource).characters)
        }
        #expect(english(AutomationOverview.When.display(name: "Studio Display").text) == "Studio Display is the active display")
        #expect(english(AutomationOverview.Action.runScripts(count: 1).text) == "Run 1 script")
        #expect(english(AutomationOverview.Action.runScripts(count: 2).text) == "Run 2 scripts")
    }
}
