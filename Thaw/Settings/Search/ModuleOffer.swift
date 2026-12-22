//
//  ModuleOffer.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import ThawModuleKit

/// A module that is off, offered where someone looks for what it does: as one search result
/// for its page, or as a line on a page whose feature it adds.
@MainActor
enum ModuleOffer {
    private static let idPrefix = "offer."

    /// The page a search result offers to turn on, or nil for an ordinary result.
    static func pane(of entry: SearchEntry) -> SettingsNavigationIdentifier? {
        entry.id.hasPrefix(idPrefix) ? entry.pane : nil
    }

    /// The search result that turns on the module behind a page.
    static func entry(for pane: SettingsNavigationIdentifier) -> SearchEntry? {
        let offer: (id: String, title: LocalizedStringResource, module: ModuleIdentifier?)
        switch pane {
        case .profiles: offer = ("profiles", "Turn On Profiles", nil)
        case .scripts: offer = ("scripts", "Turn On Scripts", .scripts)
        case .triggers: offer = ("triggers", "Turn On Triggers", .triggers)
        case .widgets: offer = ("widgets", "Turn On Widgets", .widgets)
        default: return nil
        }
        let summary = offer.module.map { ModulesSettingsPane.summary(for: $0.rawValue, state: .idle) } ?? ModulesSettingsPane.profilesSummary
        return SearchEntry(
            id: idPrefix + offer.id,
            titleKey: offer.title,
            titleText: offer.title.key,
            descriptionText: summary,
            pane: pane,
            sectionKey: nil,
            sectionText: nil,
            keywords: [],
            property: nil
        )
    }

    /// One result for each offered page that a row of the query matched, at its best match, in sidebar order.
    static func entries(
        for matches: [(item: SearchEntry, diffScore: Double)],
        offered: Set<SettingsNavigationIdentifier>
    ) -> [(item: SearchEntry, diffScore: Double)] {
        var best = [SettingsNavigationIdentifier: Double]()
        for match in matches where offered.contains(match.item.pane) {
            best[match.item.pane] = min(best[match.item.pane] ?? .infinity, match.diffScore)
        }
        return SettingsSidebarPanes.all.compactMap { pane in
            guard let score = best[pane], let entry = entry(for: pane) else { return nil }
            return (item: entry, diffScore: score)
        }
    }

    /// The pages that are off and can be turned on here: Profiles, and each module that is installed
    /// and allowed to run.
    static func offered(turnedOff: Set<SettingsNavigationIdentifier>, moduleHost: ModuleHost) -> Set<SettingsNavigationIdentifier> {
        turnedOff.filter { pane in
            guard let module = SettingsSidebarPanes.modulePanes[pane] else { return pane == .profiles }
            return canTurnOn(module, in: moduleHost)
        }
    }

    static func canTurnOn(_ module: ModuleIdentifier, in moduleHost: ModuleHost) -> Bool {
        guard let url = moduleHost.url(ofModule: module) else { return false }
        return moduleHost.modules[url]?.verdict == .launch
    }

    /// Turns on the module behind the page with the switch the Modules page has.
    static func turnOn(_ pane: SettingsNavigationIdentifier, moduleHost: ModuleHost, profiles: ProfilesFeature) {
        if let module = SettingsSidebarPanes.modulePanes[pane] {
            turnOn(module, moduleHost: moduleHost)
        } else if pane == .profiles {
            profiles.isOn = true
        }
    }

    /// Immediate, so the switch is on before the module's page opens.
    static func turnOn(_ module: ModuleIdentifier, moduleHost: ModuleHost) {
        Task.immediate { await moduleHost.setEnabled(true, identifier: module.rawValue) }
    }
}
