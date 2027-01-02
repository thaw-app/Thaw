//
//  ActiveProfileSummary.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// What the top of the Profiles page says: the active profile, why it is active, and the automatic
/// rules that apply where the menu bar is now, in the order they win.
nonisolated struct ActiveProfileSummary: Equatable {
    /// Why the profile is active. A Space or display that applied it may no longer be the current one.
    enum Reason: Equatable, Sendable {
        case you
        case focus
        case thisSpace
        case anotherSpace
        case thisDisplay
        case anotherDisplay
        case restoredAtLaunch
    }

    let profileName: String
    /// Nil when nothing recorded why, such as after the profile was deleted and restored.
    let reason: Reason?
    let rules: [ActiveProfileRule]

    /// Nil without an active profile, or while no display, Space or Focus switches profiles.
    static func make(
        activeProfileID: UUID?,
        state: ProfileActivationState,
        profiles: [ProfileMetadata],
        spaceKey: String?,
        displayUUID: String?
    ) -> ActiveProfileSummary? {
        guard let active = profiles.first(where: { $0.id == activeProfileID }) else { return nil }
        let switchesAutomatically = state.focusProfileID != nil
            || profiles.contains { $0.associatedSpaceKey != nil || $0.associatedDisplayUUID != nil }
        guard switchesAutomatically else { return nil }
        let activation = state.activation.flatMap { $0.profileID == active.id ? $0 : nil }

        let candidates: [(ActiveProfileRule.Kind, ProfileMetadata?, ProfileActivation.Source?)] = [
            (.focus, profiles.first { $0.id == state.focusProfileID }, .focus),
            (.space, spaceKey.flatMap { key in profiles.first { $0.associatedSpaceKey == key } }, spaceKey.map { .space(key: $0) }),
            (.display, displayUUID.flatMap { uuid in profiles.first { $0.associatedDisplayUUID == uuid } }, displayUUID.map { .display(uuid: $0) }),
        ]
        let rules = candidates.compactMap { kind, profile, source -> ActiveProfileRule? in
            guard let profile else { return nil }
            let applied = profile.id == active.id && activation?.source == source
            return ActiveProfileRule(kind: kind, profileID: profile.id, profileName: profile.name, applied: applied)
        }
        return ActiveProfileSummary(
            profileName: active.name,
            reason: activation.map { reason(for: $0, spaceKey: spaceKey, displayUUID: displayUUID) },
            rules: rules
        )
    }

    private static func reason(for activation: ProfileActivation, spaceKey: String?, displayUUID: String?) -> Reason {
        guard !activation.restoredAtLaunch else { return .restoredAtLaunch }
        switch activation.source {
        case .you: return .you
        case .focus: return .focus
        case let .space(key): return key == spaceKey ? .thisSpace : .anotherSpace
        case let .display(uuid): return uuid == displayUUID ? .thisDisplay : .anotherDisplay
        }
    }
}

/// An automatic rule that applies where the menu bar is now, and the profile it switches to.
nonisolated struct ActiveProfileRule: Equatable, Identifiable {
    /// In the order the rules win: a Focus over a Space, a Space over a display.
    enum Kind: Hashable, Sendable {
        case focus
        case space
        case display
    }

    let kind: Kind
    let profileID: UUID
    let profileName: String
    /// Whether this rule made the active profile active.
    let applied: Bool

    var id: Kind {
        kind
    }
}
