//
//  ActiveProfileSummaryTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// What the top of the Profiles page says about the active profile and the rules that apply where the menu bar is.
@Suite("Active profile summary")
struct ActiveProfileSummaryTests {
    private static let docked = ProfileMetadata(id: UUID(), name: "Docked", createdAt: .now, modifiedAt: .now, associatedDisplayUUID: "DOCK")
    private static let meetings = ProfileMetadata(id: UUID(), name: "Meetings", createdAt: .now, modifiedAt: .now, associatedSpaceKey: "space-2")
    private static let work = ProfileMetadata(id: UUID(), name: "Work", createdAt: .now, modifiedAt: .now)
    private static let profiles = [docked, meetings, work]

    /// The summary on Space 2 of the docked display unless a test moves the menu bar.
    private static func summary(
        active: ProfileMetadata?,
        by source: ProfileActivation.Source? = nil,
        restored: Bool = false,
        focus: ProfileMetadata? = nil,
        space: String? = "space-2",
        display: String? = "DOCK",
        profiles: [ProfileMetadata] = profiles
    ) -> ActiveProfileSummary? {
        let activation = source.map { ProfileActivation(profileID: active?.id ?? UUID(), source: $0, restoredAtLaunch: restored) }
        return ActiveProfileSummary.make(
            activeProfileID: active?.id,
            state: ProfileActivationState(activation: activation, focusProfileID: focus?.id),
            profiles: profiles,
            spaceKey: space,
            displayUUID: display
        )
    }

    @Test("The rules that apply here are listed in the order they win, with the one that applied the profile checked")
    func rulesInTheOrderTheyWin() throws {
        let summary = try #require(Self.summary(active: Self.work, by: .focus, focus: Self.work))
        #expect(summary.profileName == "Work")
        #expect(summary.reason == .focus)
        #expect(summary.rules.map(\.kind) == [.focus, .space, .display])
        #expect(summary.rules.map(\.profileName) == ["Work", "Meetings", "Docked"])
        #expect(summary.rules.map(\.applied) == [true, false, false])
    }

    struct Row: CustomTestStringConvertible, Sendable {
        let name: String
        let source: ProfileActivation.Source
        let space: String?
        let display: String?
        let reason: ActiveProfileSummary.Reason
        /// The rules listed, and whether each is checked.
        let rules: [ActiveProfileRule.Kind: Bool]

        var testDescription: String {
            name
        }
    }

    static let rows: [Row] = [
        Row(name: "This Space applied it", source: .space(key: "space-2"), space: "space-2", display: nil, reason: .thisSpace, rules: [.space: true]),
        Row(name: "A Space left since applied it", source: .space(key: "space-2"), space: "space-9", display: "DOCK", reason: .anotherSpace, rules: [.display: false]),
        Row(name: "This display applied it", source: .display(uuid: "DOCK"), space: nil, display: "DOCK", reason: .thisDisplay, rules: [.display: true]),
        Row(name: "A display left since applied it", source: .display(uuid: "DOCK"), space: nil, display: "BUILTIN", reason: .anotherDisplay, rules: [:]),
        Row(name: "Picked by hand where a rule names it", source: .you, space: nil, display: "DOCK", reason: .you, rules: [.display: false]),
    ]

    @Test("Why the profile is active, and which rule here applied it", arguments: rows)
    func reasons(row: Row) throws {
        let active = switch row.source {
        case .space: Self.meetings
        default: Self.docked
        }
        let summary = try #require(Self.summary(active: active, by: row.source, space: row.space, display: row.display))
        #expect(summary.reason == row.reason)
        #expect(Dictionary(uniqueKeysWithValues: summary.rules.map { ($0.kind, $0.applied) }) == row.rules)
    }

    @Test("A profile kept at launch says so, and the rule that kept it stays checked")
    func restoredAtLaunch() throws {
        let summary = try #require(Self.summary(active: Self.docked, by: .display(uuid: "DOCK"), restored: true, space: nil))
        #expect(summary.reason == .restoredAtLaunch)
        #expect(summary.rules.map(\.applied) == [true])
    }

    @Test("A rule that names another profile now isn't checked, and a record for another profile says nothing")
    func staleRecords() throws {
        let reassigned = ProfileMetadata(id: Self.docked.id, name: "Docked", createdAt: .now, modifiedAt: .now, associatedDisplayUUID: "BUILTIN")
        let movedOn = [reassigned, ProfileMetadata(id: UUID(), name: "Desk", createdAt: .now, modifiedAt: .now, associatedDisplayUUID: "DOCK")]
        let moved = try #require(Self.summary(active: reassigned, by: .display(uuid: "DOCK"), space: nil, profiles: movedOn))
        #expect(moved.rules.map(\.profileName) == ["Desk"])
        #expect(moved.rules.map(\.applied) == [false])

        let state = ProfileActivationState(activation: ProfileActivation(profileID: Self.work.id, source: .you))
        let other = try #require(ActiveProfileSummary.make(activeProfileID: Self.docked.id, state: state, profiles: Self.profiles, spaceKey: nil, displayUUID: nil))
        #expect(other.reason == nil)
    }

    @Test("Nothing is said without an active profile, or while nothing switches profiles by itself")
    func nothingToSay() {
        #expect(Self.summary(active: nil) == nil)
        #expect(Self.summary(active: Self.work, by: .you, profiles: [Self.work]) == nil)
        #expect(Self.summary(active: Self.work, by: .focus, focus: Self.work, profiles: [Self.work]) != nil, "a Focus filter switches profiles")
    }
}
