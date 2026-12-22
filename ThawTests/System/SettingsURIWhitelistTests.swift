//
//  SettingsURIWhitelistTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

/// Keeps the thaw:// promises on the Privacy pane honest.
///
/// The pane tells the user four things: an app Thaw does not recognise cannot
/// change a setting, approval is asked for once and then remembered, an
/// approved app stays pinned to the signature it was approved with, and
/// removing it takes the access away. These tests make SettingsURIHandler,
/// the gate every external write passes through, enforce those claims.
///
/// Each test points Defaults.store at a throwaway suite first, so none of
/// this touches the tester's real com.stonerl.Thaw domain or approved apps.
@MainActor
@Suite("Settings URI whitelist gate", .serialized)
struct SettingsURIWhitelistTests {
    /// A bundle identifier no installed app can claim.
    private func unclaimedBundleID(_ label: String) -> String {
        "com.example.thawtests.\(label).\(UUID().uuidString)"
    }

    /// A sender as the Apple Event's validated signature would name it.
    private func sender(_ bundleID: String, team: String? = nil, hash: String? = "c0ffee") -> SettingsURISender {
        SettingsURISender(bundleIdentifier: bundleID, teamIdentifier: team, codeHash: hash)
    }

    // MARK: - Asking for approval

    @Test("Allow approves the app, pinned to its team or, without one, to its code hash", .scratchDefaults, arguments: ["TEAMID1234", nil])
    func allowApprovesAndPins(team: String?) throws {
        let app = sender(unclaimedBundleID("asked"), team: team)
        var shown: NSAlert?
        let approved = SettingsURIHandler.promptForAuthorization(sender: app) { alert in
            shown = alert
            return .alertFirstButtonReturn
        }

        #expect(approved)
        #expect(SettingsURIHandler.isWhitelisted(sender: app))
        #expect(!SettingsURIHandler.isWhitelisted(sender: sender(app.bundleIdentifier, team: "OTHERTEAM1", hash: "beef")))
        let alert = try #require(shown)
        #expect(alert.buttons.map(\.title) == [String(localized: "Allow"), String(localized: "Deny")])
        #expect(alert.messageText.contains(app.displayName))
        let signature = team.map { String(localized: "Signed by: \($0)") } ?? String(localized: "Warning: This app is not code-signed.")
        #expect(alert.informativeText.hasSuffix(signature))
    }

    @Test("Anything but Allow approves nothing", .scratchDefaults, arguments: [NSApplication.ModalResponse.alertSecondButtonReturn, .abort, .stop])
    func denyApprovesNothing(response: NSApplication.ModalResponse) {
        let app = sender(unclaimedBundleID("denied"), team: "TEAMID1234")
        #expect(!SettingsURIHandler.promptForAuthorization(sender: app) { _ in response })
        #expect(SettingsURIHandler.getWhitelist().isEmpty)
        #expect(!SettingsURIHandler.isWhitelisted(sender: app))
    }

    // MARK: - Who may write

    @Test("An app that was never approved does not pass the gate", .scratchDefaults)
    func unapprovedSenderIsRefused() {
        #expect(SettingsURIHandler.getWhitelist().isEmpty, "A fresh install approves nobody")
        #expect(!SettingsURIHandler.isWhitelisted(sender: sender(unclaimedBundleID("stranger"))))
    }

    @Test("A request whose sender cannot be identified does not pass the gate", .scratchDefaults)
    func unidentifiedSenderIsRefused() {
        // The Apple Event carries no validated signature, or the process it
        // named is gone. Anonymous has to mean refused, not "unknown app".
        #expect(!SettingsURIHandler.isWhitelisted(sender: nil))
        #expect(!SettingsURIHandler.isWhitelisted(sender: sender("")))
    }

    @Test("Approving an app grants access, and the approval is written where a relaunch will find it", .scratchDefaults)
    func approvalGrantsAccessAndPersists() {
        let scratch = Defaults.store
        let bundleID = unclaimedBundleID("approved")
        SettingsURIHandler.addToWhitelist(bundleId: bundleID, teamIdentifier: "TEAMID1234")

        #expect(SettingsURIHandler.isWhitelisted(sender: sender(bundleID, team: "TEAMID1234")))
        #expect(SettingsURIHandler.getWhitelist() == [bundleID])

        // Read the suite directly rather than through the handler: the
        // pane promises the approval survives a quit, so it has to be in
        // the defaults domain and not cached for the life of the process.
        let persisted = scratch.stringArray(forKey: Defaults.Key.settingsURIWhitelist.rawValue)
        #expect(persisted == [bundleID], "The approval must be on disk, not only in memory")
    }

    @Test("Approving the same app twice leaves one entry", .scratchDefaults)
    func approvalIsNotDuplicated() {
        let bundleID = unclaimedBundleID("twice")
        SettingsURIHandler.addToWhitelist(bundleId: bundleID)
        SettingsURIHandler.addToWhitelist(bundleId: bundleID)

        // A duplicate would survive a single removal and silently keep the
        // access the user believes they just revoked.
        #expect(SettingsURIHandler.getWhitelist() == [bundleID])
    }

    @Test("Removing an app revokes its access and forgets the signature it was pinned to", .scratchDefaults)
    func removalRevokesAccessAndForgetsTheSignature() {
        let scratch = Defaults.store
        let bundleID = unclaimedBundleID("revoked")
        SettingsURIHandler.addToWhitelist(bundleId: bundleID, teamIdentifier: "TEAMID1234")
        SettingsURIHandler.removeFromWhitelist(bundleId: bundleID)

        #expect(!SettingsURIHandler.isWhitelisted(sender: sender(bundleID, team: "TEAMID1234")))
        #expect(SettingsURIHandler.getWhitelist().isEmpty)

        // The stored team identifier has to go with the entry. Left
        // behind, an app re-approved under the same bundle id would
        // inherit a pin the user never granted it.
        let identities = scratch.data(forKey: Defaults.Key.settingsURISigningIdentities.rawValue)
            .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        #expect(identities[bundleID] == nil, "Revoking must not leave the old signature behind")
    }

    @Test("Being on the list is not enough: an approval pinned to a team identifier dies with it", .scratchDefaults)
    func signatureDriftRevokesAccess() {
        // Another app claiming the approved bundle id, unsigned or signed by
        // another team, is refused even though the id is on the list.
        let bundleID = unclaimedBundleID("pinned")
        SettingsURIHandler.addToWhitelist(bundleId: bundleID, teamIdentifier: "TEAMID1234")

        #expect(SettingsURIHandler.getWhitelist() == [bundleID], "Still listed…")
        #expect(!SettingsURIHandler.isWhitelisted(sender: sender(bundleID)), "…and still refused")
        #expect(!SettingsURIHandler.isWhitelisted(sender: sender(bundleID, team: "OTHERTEAM1")))
    }

    @Test("An approval without a team is pinned to the approved code hash", .scratchDefaults)
    func noTeamApprovalNeedsTheSameCode() {
        let scratch = Defaults.store
        let bundleID = unclaimedBundleID("adhoc")
        SettingsURIHandler.addToWhitelist(bundleId: bundleID, codeHash: "aaaa")

        #expect(SettingsURIHandler.isWhitelisted(sender: sender(bundleID, hash: "aaaa")))
        #expect(!SettingsURIHandler.isWhitelisted(sender: sender(bundleID, hash: "bbbb")), "Other unsigned code is refused")
        #expect(!SettingsURIHandler.isWhitelisted(sender: sender(bundleID, hash: nil)))

        let hashes = scratch.data(forKey: Defaults.Key.settingsURICodeHashes.rawValue)
            .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        #expect(hashes[bundleID] == "aaaa")

        SettingsURIHandler.removeFromWhitelist(bundleId: bundleID)
        let remaining = scratch.data(forKey: Defaults.Key.settingsURICodeHashes.rawValue)
            .flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        #expect(remaining[bundleID] == nil, "Revoking forgets the code hash too")
    }

    @Test("An older approval with neither team nor code hash asks again, then is upgraded", .scratchDefaults)
    func legacyNoTeamApprovalIsUpgraded() {
        let bundleID = unclaimedBundleID("legacy")
        SettingsURIHandler.addToWhitelist(bundleId: bundleID)
        #expect(!SettingsURIHandler.isWhitelisted(sender: sender(bundleID, hash: "aaaa")), "No pin yet, so the user is asked")

        // Approving the prompt records the sender's code hash on the existing entry.
        SettingsURIHandler.addToWhitelist(bundleId: bundleID, codeHash: "aaaa")
        #expect(SettingsURIHandler.getWhitelist() == [bundleID])
        #expect(SettingsURIHandler.isWhitelisted(sender: sender(bundleID, hash: "aaaa")))
    }

    @Test("Approving an app again replaces the identity it was pinned to", .scratchDefaults)
    func reapprovalReplacesThePin() {
        let bundleID = unclaimedBundleID("repinned")
        SettingsURIHandler.addToWhitelist(bundleId: bundleID, codeHash: "aaaa")
        SettingsURIHandler.addToWhitelist(bundleId: bundleID, teamIdentifier: "TEAMID1234")

        #expect(SettingsURIHandler.isWhitelisted(sender: sender(bundleID, team: "TEAMID1234")))
        #expect(!SettingsURIHandler.isWhitelisted(sender: sender(bundleID, hash: "aaaa")), "The old code hash no longer counts")

        // A plain add from the settings pane keeps the pin it already has.
        SettingsURIHandler.addToWhitelist(bundleId: bundleID)
        #expect(SettingsURIHandler.isWhitelisted(sender: sender(bundleID, team: "TEAMID1234")))
    }

    @Test("The whole surface is off until the user turns it on", .scratchDefaults)
    func featureGateDefaultsOff() {
        #expect(!SettingsURIHandler.isEnabled(), "thaw:// settings writes are opt-in")
        Defaults.set(true, forKey: .settingsURIEnabled)
        #expect(SettingsURIHandler.isEnabled())
    }

    // MARK: - What may be written

    @Test("The keys that guard the gate are not reachable through the gate")
    func theGateIsNotReachableThroughItself() {
        // An app that could write these would approve itself, un-pin its own
        // signature, or switch the surface on behind the user's back. They
        // have to stay off the published key list for good.
        let published = SettingsURIHandler.supportedBooleanKeys
            + SettingsURIHandler.doubleKeys
            + SettingsURIHandler.enumKeys
            + SettingsURIHandler.perDisplayKeys
        // An empty list is not a pass: it would satisfy every check below.
        #expect(!published.isEmpty, "No keys were published; the allow-list check proves nothing")

        for key in ["settingsURIEnabled", "settingsURIWhitelist", "settingsURISigningIdentities", "settingsURICodeHashes"] {
            #expect(!published.contains(key))
            #expect(!SettingsURIHandler.isValidSettingsKey(key), "\(key) must not be settable over thaw://")
        }

        for key in published {
            let lowered = key.lowercased()
            #expect(
                !lowered.contains("settingsuri") && !lowered.contains("whitelist"),
                "\(key) looks like part of the authorization machinery and must not be published"
            )
        }
    }

    @Test("An unrecognised key is refused and writes nothing", .scratchDefaults)
    func unknownKeyWritesNothing() {
        let scratch = Defaults.store
        let sender = unclaimedBundleID("sender")

        #expect(!SettingsURIHandler.handleSet(key: "notASetting", value: "true", sender: sender))
        #expect(!SettingsURIHandler.handleToggle(key: "notASetting", sender: sender))
        #expect(!SettingsURIHandler.handleSet(key: "settingsURIWhitelist", value: "true", sender: sender))

        #expect(scratch.object(forKey: "notASetting") == nil, "A refused write must not fall through")
        #expect(
            scratch.stringArray(forKey: Defaults.Key.settingsURIWhitelist.rawValue) == nil,
            "A refused write must not reach the approval list"
        )
    }

    @Test("Ice-era key names still resolve to their current spelling")
    func legacyKeyNamesStillResolve() {
        // Scripts written before the rename keep working; a dropped alias is a
        // silent breakage in somebody's automation, not a visible error.
        #expect(SettingsURIHandler.canonicalKey("showIceIcon") == "showThawIcon")
        #expect(SettingsURIHandler.canonicalKey("useIceBar") == "useThawBar")
        #expect(SettingsURIHandler.isValidSettingsKey("showIceIcon"))
        #expect(SettingsURIHandler.canonicalKey("showThawIcon") == "showThawIcon", "Current names pass through")
    }

    // MARK: - Adding an app by hand

    @Test("An app added by hand is pinned to its own signature, so its requests pass", .scratchDefaults)
    func manualAddIsPinned() {
        let settings = PrivacySettings()
        let teamApp = unclaimedBundleID("manual-team")
        let adhocApp = unclaimedBundleID("manual-adhoc")
        let url = URL(fileURLWithPath: "/Applications/Example.app")

        #expect(settings.addToWhitelist(appAt: url, bundleID: teamApp) { _ in sender(teamApp, team: "TEAMID1234") })
        #expect(settings.addToWhitelist(appAt: url, bundleID: adhocApp) { _ in sender(adhocApp, hash: "aaaa") })

        #expect(SettingsURIHandler.isWhitelisted(sender: sender(teamApp, team: "TEAMID1234")))
        #expect(!SettingsURIHandler.isWhitelisted(sender: sender(teamApp, team: "OTHERTEAM1")))
        #expect(SettingsURIHandler.isWhitelisted(sender: sender(adhocApp, hash: "aaaa")))
        #expect(!SettingsURIHandler.isWhitelisted(sender: sender(adhocApp, hash: "bbbb")))
        #expect(settings.whitelistedApps.map(\.bundleId).sorted() == [adhocApp, teamApp].sorted())
    }

    @Test("A hand-picked app whose signature can't be read or names another app is not added", .scratchDefaults)
    func manualAddRefusesUnsignedOrMismatched() {
        let settings = PrivacySettings()
        let bundleID = unclaimedBundleID("manual-refused")
        let url = URL(fileURLWithPath: "/Applications/Example.app")

        #expect(!settings.addToWhitelist(appAt: url, bundleID: bundleID) { _ in nil })
        #expect(!settings.addToWhitelist(appAt: url, bundleID: bundleID) { _ in sender("com.example.other", team: "TEAMID1234") })
        #expect(!settings.addToWhitelist(appAt: url, bundleID: bundleID) { _ in sender(bundleID, team: nil, hash: nil) })
        #expect(SettingsURIHandler.getWhitelist().isEmpty)
    }
}
