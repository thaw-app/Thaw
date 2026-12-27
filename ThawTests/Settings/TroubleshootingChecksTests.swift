//
//  TroubleshootingChecksTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// What Troubleshooting's symptom checks find in a snapshot of the app, and what they offer to do about it.
@MainActor
@Suite("Troubleshooting checks")
struct TroubleshootingChecksTests {
    /// A Mac with nothing wrong: one display, a profile you chose, items in every section.
    private static let healthy = TroubleshootingFacts(
        itemCount: 6,
        hiddenItemCount: 2,
        isAlwaysHiddenSectionEnabled: true,
        activeProfile: .init(name: "Work", activation: ProfileActivation(profileID: UUID(), source: .you)),
        displays: [.init(name: "Studio Display")]
    )

    private func checks(_ symptom: TroubleshootingSymptom, _ change: (inout TroubleshootingFacts) -> Void = { _ in }) -> [TroubleshootingCheck] {
        var facts = Self.healthy
        change(&facts)
        return TroubleshootingChecks.checks(for: symptom, facts: facts)
    }

    private func flagged(_ checks: [TroubleshootingCheck]) -> [String] {
        checks.filter { !$0.isOK }.map(\.id)
    }

    private func sentence(_ id: String, in checks: [TroubleshootingCheck]) -> String? {
        checks.first { $0.id == id }.map { String(localized: $0.sentence) }
    }

    @Test("With nothing wrong every check passes, and each symptom offers its own actions", arguments: TroubleshootingSymptom.allCases)
    func healthyMac(symptom: TroubleshootingSymptom) {
        let found = checks(symptom)
        #expect(!found.isEmpty)
        #expect(flagged(found).isEmpty)
        #expect(TroubleshootingChecks.actions(for: symptom, checks: found, turnedOff: []) == Array(symptom.defaultActions.prefix(2)))
    }

    @Test("A missing icon names what hides it, and the first two fixes come from what was found")
    func missingIcon() {
        let found = checks(.iconMissing) {
            $0.switchedOffApps = ["Weather"]
            $0.alwaysHiddenItems = ["Clock"]
            $0.alwaysHiddenGesture = .optionClick
            $0.zenCause = .screenShared
        }
        #expect(flagged(found) == ["switchedOff", "alwaysHidden", "zenMode"])
        #expect(sentence("switchedOff", in: found)?.contains("Weather") == true)
        #expect(found.first { $0.id == "alwaysHidden" }?.detail.map { String(localized: $0) }?.hasPrefix("Option-click") == true)
        #expect(found.first { $0.id == "zenMode" }?.detail.map { String(localized: $0) } == String(localized: ZenModeCause.screenShared.explanation))
        #expect(TroubleshootingChecks.actions(for: .iconMissing, checks: found, turnedOff: []) == [.menuBarSystemSettings, .layout])
    }

    @Test("A list of switched-off apps that can't be read is not taken for none")
    func unreadableSwitches() {
        let found = checks(.iconMissing) { $0.switchedOffApps = nil }
        #expect(flagged(found) == ["switchedOff"])
        #expect(found.first { $0.id == "switchedOff" }?.action == .menuBarSystemSettings)
    }

    @Test("What macOS leaves off is told apart: no room, an app outside Applications, or a reason Thaw can't name")
    func undrawnItems() {
        let noRoom = checks(.iconMissing) {
            $0.isOutOfRoom = true
            $0.notDrawn = ["Notes"]
        }
        #expect(sentence("drawn", in: noRoom)?.contains("no room") == true)
        #expect(sentence("drawn", in: noRoom)?.contains("Notes") == true)

        let outside = checks(.iconMissing) {
            $0.notDrawn = ["Notes"]
            $0.hiddenByMacOS = [.init(name: "Notes", place: .movable)]
        }
        #expect(sentence("drawn", in: outside)?.contains("outside the Applications folder") == true)

        let keptByItsApp = checks(.iconMissing) {
            $0.notDrawn = ["Notes"]
            $0.hiddenByMacOS = [.init(name: "Notes", place: .keptByItsApp)]
        }
        #expect(sentence("drawn", in: keptByItsApp)?.contains("outside the Applications folder") == false)

        let unknown = checks(.iconMissing) { $0.notDrawn = ["Notes"] }
        #expect(sentence("drawn", in: unknown)?.contains("can't tell why") == true)
        for found in [noRoom, outside, keptByItsApp, unknown] {
            #expect(flagged(found) == ["drawn"])
        }
    }

    @Test("Permissions and items Thaw can't see come first for a missing icon and a wrong order")
    func cantRead() {
        let missing = checks(.iconMissing) {
            $0.hasAccessibility = false
            $0.hasLayoutAccess = false
            $0.appsOutOfReach = ["Music"]
        }
        #expect(flagged(missing) == ["accessibility", "layoutAccess", "readsMenuBar"])
        #expect(flagged(checks(.wrongOrder) { $0.itemCount = 0 }) == ["readsMenuBar"])
    }

    @Test("The icon check follows where macOS has the icon, and its click is checked only while it is there", arguments: [
        TroubleshootingFacts.IconPlacement.turnedOff, .deniedBySystem, .menuBarFull, .notPlaced, .outsideApplications,
    ])
    func iconPlacement(_ placement: TroubleshootingFacts.IconPlacement) {
        let found = checks(.hiddenItemsWontShow) {
            $0.icon = placement
            $0.iconClick = .search
        }
        #expect(flagged(found) == ["icon"])
        #expect(!found.contains { $0.id == "iconClick" })
    }

    @Test("Hidden items that won't show are explained by Zen Mode, an empty Hidden, a click that searches and gestures that are off")
    func hiddenItems() {
        let found = checks(.hiddenItemsWontShow) {
            $0.zenCause = .turnedOnByYou
            $0.hiddenItemCount = 0
            $0.iconClick = .search
            $0.revealsFromMenuBar = false
        }
        #expect(flagged(found) == ["zenMode", "hidden", "iconClick", "reveal"])
        #expect(!flagged(checks(.hiddenItemsWontShow) { $0.iconClick = .swap }).contains("iconClick"), "a swap shows hidden items too")
    }

    @Test("Always Hidden is checked only while the section is on")
    func alwaysHiddenSection() {
        let found = checks(.hiddenItemsWontShow) {
            $0.isAlwaysHiddenSectionEnabled = false
            $0.alwaysHiddenItems = ["Clock"]
        }
        #expect(!found.contains { $0.id == "alwaysHidden" })
    }

    @Test("A profile a rule applied explains a changed order or look; one you chose or that carried over doesn't", arguments: [
        (ProfileActivation.Source.focus, false, false),
        (.space(key: "space-2"), false, false),
        (.display(uuid: "DOCK"), false, false),
        (.focus, true, true),
        (.you, false, true),
    ])
    func profile(source: ProfileActivation.Source, restored: Bool, isOK: Bool) {
        for symptom in [TroubleshootingSymptom.wrongOrder, .looksDifferent] {
            let found = checks(symptom) {
                $0.activeProfile = .init(name: "Work", activation: ProfileActivation(profileID: UUID(), source: source, restoredAtLaunch: restored))
            }
            #expect(found.first { $0.id == "profile" }?.isOK == isOK)
        }
    }

    @Test("Without a profile, or a record of why it is active, there is no profile check")
    func noProfile() {
        #expect(!checks(.looksDifferent) { $0.activeProfile = nil }.contains { $0.id == "profile" })
        #expect(!checks(.wrongOrder) { $0.activeProfile = .init(name: "Work") }.contains { $0.id == "profile" })
    }

    @Test("Manual arrangement explains a wrong order")
    func manualArrangement() {
        #expect(flagged(checks(.wrongOrder) { $0.isManualArrangement = true }) == ["arrangement"])
    }

    @Test("A different look is Thaw's own drawing, a Space's own look, or another Space's")
    func look() {
        #expect(flagged(checks(.looksDifferent) { $0.drawsOwnLook = true }) == ["ownLook"])
        #expect(flagged(checks(.looksDifferent) { $0.activeSpaceHasOwnLook = true }) == ["spaceLook"])
        let other = checks(.looksDifferent) { $0.otherSpacesHaveOwnLook = true }
        #expect(sentence("spaceLook", in: other)?.contains("Other Spaces") == true)
    }

    @Test("Each display says whether its setting or a fallback opened the Thaw Bar")
    func thawBarDisplays() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 15)))
        let fallback = ThawBarFallback(displayID: 2, reason: .itemsDontFit, date: now.addingTimeInterval(-600))
        let facts = TroubleshootingFacts(displays: [
            .init(name: "Built-in", usesThawBar: true),
            .init(name: "Studio Display", fallback: fallback),
            .init(name: "Projector", usesThawBarForAlwaysHidden: true),
            .init(name: "TV"),
        ])
        let found = TroubleshootingChecks.checks(for: .thawBarOpens, facts: facts, now: now, calendar: calendar)
        #expect(found.map(\.isOK) == [false, false, false, true])
        #expect(Set(found.map(\.id)).count == found.count, "displays with one name still have their own rows")
        let time = ThawBarFallbackNotice.time(of: fallback.date, now: now, calendar: calendar)
        #expect(found[1].detail.map { String(localized: $0) }?.contains(time) == true)
    }

    @Test("Open Thaw Bar opens on the first display a check flagged, and Visibility on one set to the Thaw Bar")
    func thawBarActionSelectsDisplay() {
        let facts = TroubleshootingFacts(displays: [
            .init(name: "TV", uuid: "tv"),
            .init(name: "Projector", uuid: "projector", usesThawBarForAlwaysHidden: true),
            .init(name: "Built-in", uuid: "built-in", usesThawBar: true),
        ])
        let found = TroubleshootingChecks.checks(for: .thawBarOpens, facts: facts)
        #expect(TroubleshootingChecks.selection(for: .thawBar, checks: found) == .display("projector"))
        #expect(TroubleshootingChecks.selection(for: .visibility, checks: found) == .display("built-in"))
        #expect(TroubleshootingChecks.selection(for: .layout, checks: found) == nil)
    }

    @Test("A page that is turned off is never offered")
    func turnedOffPages() {
        let found = checks(.looksDifferent) { $0.drawsOwnLook = true }
        #expect(TroubleshootingChecks.actions(for: .looksDifferent, checks: found, turnedOff: [.profiles]) == [.appearance])
    }

    @Test("The facts cross the link whole")
    func factsRoundTrip() throws {
        var facts = Self.healthy
        facts.icon = .menuBarFull
        facts.iconClick = .swap
        facts.alwaysHiddenGesture = .doubleClick
        facts.hiddenByMacOS = [.init(name: "Notes", place: .keptByItsApp)]
        facts.switchedOffApps = nil
        facts.zenCause = .camera
        facts.activeProfile = .init(name: "Work", activation: ProfileActivation(profileID: UUID(), source: .space(key: "space-2")))
        facts.displays = [.init(name: "Built-in", uuid: "built-in", fallback: ThawBarFallback(displayID: 1, reason: .notchOverflow, date: Date(timeIntervalSince1970: 1000)))]
        let data = try #require(SettingsLinkPayload.encode(facts))
        #expect(SettingsLinkPayload.decode(TroubleshootingFacts.self, from: data) == facts)
    }
}
