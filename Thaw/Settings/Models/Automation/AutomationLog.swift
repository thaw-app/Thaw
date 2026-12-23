//
//  AutomationLog.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Observation
import ThawModuleKit

/// Something Thaw did on its own, for the Modules page's Recently list.
nonisolated struct AutomationEvent: Codable, Equatable, Identifiable, Sendable {
    enum Kind: Codable, Equatable, Sendable {
        case appliedProfile(name: String, cause: ProfileCause)
        case zenModeOn(ZenModeCause)
        /// Zen Mode went off because what turned it on ended.
        case zenModeOff(ZenModeCause)
        /// A trigger showed items while its app runs.
        case showedItems(count: Int, app: String)
    }

    /// What applied a profile, with the name its rule shows.
    enum ProfileCause: Codable, Equatable, Sendable {
        case focus
        case space(name: String?)
        case display(name: String?)
    }

    var id = UUID()
    var date: Date
    var kind: Kind

    /// The event for an activation that applied a profile on its own. Nil for one you chose, or one
    /// Thaw only kept at launch.
    static func applied(_ activation: ProfileActivation?, profiles: [ProfileMetadata]) -> Kind? {
        guard let activation, !activation.restoredAtLaunch,
              let profile = profiles.first(where: { $0.id == activation.profileID })
        else {
            return nil
        }
        let cause: ProfileCause
        switch activation.source {
        case .you:
            return nil
        case .focus:
            cause = .focus
        case let .space(key):
            cause = .space(name: profile.associatedSpaceKey == key ? profile.associatedSpaceName : nil)
        case let .display(uuid):
            cause = .display(name: profile.associatedDisplayUUID == uuid ? profile.associatedDisplayName : nil)
        }
        return .appliedProfile(name: profile.name, cause: cause)
    }

    /// The event for an automatic Zen Mode request, from Zen Mode and its cause before and after it.
    /// Nil when the request changed nothing.
    static func zenMode(wasOn: Bool, isOn: Bool, causeBefore: ZenModeCause?, causeAfter: ZenModeCause?) -> Kind? {
        switch (wasOn, isOn) {
        case (false, true):
            causeAfter.flatMap { $0.isAutomatic ? .zenModeOn($0) : nil }
        case (true, false):
            causeBefore.map(Kind.zenModeOff)
        default:
            nil
        }
    }

    /// The app of the first switched-on trigger that names the item.
    static func app(holding identifier: String, in rules: [SavedTriggers.Rule]) -> String? {
        rules.first { rule in
            rule.isEnabled && rule.targets.contains { MenuBarItemTag.canonicalPersistentIdentifier($0.id) == identifier }
        }?.appName
    }
}

/// The last few things Thaw did on its own since it started. Kept in memory only; the settings
/// process shows the app's.
@MainActor
@Observable
final class AutomationLog {
    /// The app's log, which the sources write to and the settings process mirrors.
    static let shared = AutomationLog()

    static let limit = 10
    /// A trigger asks for its items one by one, so holds this close together are one event.
    static let mergeWindow: TimeInterval = 2

    /// Newest first.
    private(set) var events: [AutomationEvent] = []

    func record(_ kind: AutomationEvent.Kind, at date: Date = .now) {
        events = Self.adding(kind, at: date, to: events)
    }

    /// Shows the app's events in the settings process.
    func mirror(_ events: [AutomationEvent]) {
        if self.events != events {
            self.events = events
        }
    }

    /// Notes a profile that a Focus, Space or display applied.
    func noteActivation(_ activation: ProfileActivation?, profiles: [ProfileMetadata]) {
        if let kind = AutomationEvent.applied(activation, profiles: profiles) {
            record(kind)
        }
    }

    /// Notes an item the Triggers module asked to keep shown. Other apps' holds aren't triggers.
    func noteHold(of identifier: String, by sender: String) {
        guard let host = Bundle.main.bundleIdentifier, sender == SavedTriggers.domain(hostBundleIdentifier: host),
              case let .rules(rules) = SavedTriggers.read(moduleDefaults: UserDefaults(suiteName: sender)),
              let app = AutomationEvent.app(holding: identifier, in: rules)
        else {
            return
        }
        record(.showedItems(count: 1, app: app))
    }

    static func adding(_ kind: AutomationEvent.Kind, at date: Date, to events: [AutomationEvent]) -> [AutomationEvent] {
        if case let .showedItems(count, app) = kind,
           var latest = events.first,
           case let .showedItems(shown, latestApp) = latest.kind,
           latestApp == app,
           date.timeIntervalSince(latest.date) < mergeWindow
        {
            latest.kind = .showedItems(count: shown + count, app: app)
            return [latest] + events.dropFirst()
        }
        return Array(([AutomationEvent(date: date, kind: kind)] + events).prefix(limit))
    }
}
