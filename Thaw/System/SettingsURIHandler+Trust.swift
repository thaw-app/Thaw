//
//  SettingsURIHandler+Trust.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import ThawModuleKit

extension SettingsURIHandler {
    /// Apps from the same developer that may control settings without the authorization prompt.
    /// Any app can claim a bundle ID, so the app must also carry this app's team ID.
    static let builtInTrustedBundleIDs: Set<String> = ["com.thaw.floe"]

    /// Whether a sender is trusted without asking: a built-in bundle ID signed by this app's team.
    /// An unsigned build of either side has no team and is never trusted this way.
    static func isBuiltInTrusted(
        bundleId: String,
        senderTeamID: String?,
        ownTeamID: String?,
        ownBundleID: String? = Bundle.main.bundleIdentifier
    ) -> Bool {
        guard isBuiltInBundleID(bundleId, ownBundleID: ownBundleID),
              let senderTeamID, let ownTeamID
        else { return false }
        return senderTeamID == ownTeamID
    }

    /// A partner app from the list, or one of this Thaw's own modules, which
    /// are named after its bundle ID: com.stonerl.Thaw.module.triggers.
    static func isBuiltInBundleID(_ bundleId: String, ownBundleID: String?) -> Bool {
        if builtInTrustedBundleIDs.contains(bundleId) {
            return true
        }
        guard let ownBundleID else { return false }
        let prefix = ownBundleID + ModuleLaunchEnvironment.moduleBundleSeparator
        let name = bundleId.dropFirst(prefix.count)
        return bundleId.hasPrefix(prefix) && !name.isEmpty && !name.contains(".")
    }

    /// Whether the sender is a built-in trusted sender, judged by its own signature.
    /// Such a sender also works while the Settings URI feature is switched off.
    /// The own team lookup is a parameter so the rule can be tested without a signed build.
    static func isBuiltInTrustedSender(
        _ sender: SettingsURISender?,
        ownTeamID: () -> String? = { teamIdentifier(ofAppAt: Bundle.main.bundleURL, logName: "this app") }
    ) -> Bool {
        guard let sender, isBuiltInBundleID(sender.bundleIdentifier, ownBundleID: Bundle.main.bundleIdentifier) else {
            return false
        }
        return isBuiltInTrusted(
            bundleId: sender.bundleIdentifier,
            senderTeamID: sender.teamIdentifier,
            ownTeamID: ownTeamID()
        )
    }

    /// The team identifier in the code signature of the app at appURL, read without validating it.
    static func teamIdentifier(ofAppAt appURL: URL, logName bundleId: String) -> String? {
        do throws(CodeSignature.Failure) {
            return try teamIdentifier(of: CodeSignature(appAt: appURL), logName: bundleId)
        } catch {
            diagLog.debug("Settings URI: Failed to create static code for \(bundleId): \(error.status)")
            return nil
        }
    }

    /// The team identifier in signature, read without validating it.
    static func teamIdentifier(of signature: CodeSignature, logName bundleId: String) -> String? {
        do throws(CodeSignature.Failure) {
            if let teamId = try CodeSignature.teamIdentifier(in: signature.signingInformation()) {
                return teamId
            }
            diagLog.debug("Settings URI: No team identifier found for \(bundleId)")
        } catch {
            diagLog.debug("Settings URI: Failed to get signing info for \(bundleId): \(error.status)")
        }
        return nil
    }

    private static func loadIdentityMap(_ key: Defaults.Key) -> [String: String] {
        guard let data = Defaults.data(forKey: key),
              let identities = try? JSONDecoder().decode([String: String].self, from: data)
        else {
            return [:]
        }
        return identities
    }

    private static func saveIdentityMap(_ identities: [String: String], key: Defaults.Key) {
        if let data = try? JSONEncoder().encode(identities) {
            Defaults.set(data, forKey: key)
        }
    }

    /// Checks that the sender is approved and is the same code it was approved as.
    static func isWhitelisted(
        sender: SettingsURISender?,
        builtInTrust: (SettingsURISender) -> Bool = { isBuiltInTrustedSender($0) }
    ) -> Bool {
        guard let sender, !sender.bundleIdentifier.isEmpty else {
            diagLog.warning("Settings URI: No sender identity provided")
            return false
        }
        let bundleId = sender.bundleIdentifier

        if builtInTrust(sender) {
            diagLog.debug("Settings URI: Authorized built-in request from \(bundleId)")
            return true
        }

        let whitelist = Defaults.stringArray(forKey: .settingsURIWhitelist) ?? []
        guard whitelist.contains(bundleId) else {
            diagLog.debug("Settings URI: Unauthorized request from \(bundleId)")
            return false
        }

        let storedTeamId = loadIdentityMap(.settingsURISigningIdentities)[bundleId]
        let storedCodeHash = loadIdentityMap(.settingsURICodeHashes)[bundleId]
        guard sender.matchesGrant(storedTeamIdentifier: storedTeamId, storedCodeHash: storedCodeHash) else {
            diagLog.warning("Settings URI: Code signature of \(bundleId) does not match its approval")
            return false
        }

        diagLog.debug("Settings URI: Authorized request from \(bundleId)")
        return true
    }

    /// Shows NSAlert confirmation dialog for first-time authorization.
    /// Returns true if user approves, false otherwise. Only tests pass ask, to answer without a dialog.
    static func promptForAuthorization(
        sender: SettingsURISender,
        ask: (NSAlert) -> NSApplication.ModalResponse = { $0.runModal() }
    ) -> Bool {
        let bundleId = sender.bundleIdentifier
        let appName = sender.displayName
        let teamId = sender.teamIdentifier

        let alert = NSAlert()
        alert.messageText = String(localized: "Allow “\(appName)” to control \(Constants.displayName) settings?")

        let baseText = String(
            localized: """
            If granted, this app will be able to:

            • Read current settings and configurations
            • Turn features and options on or off
            • Adjust timing values (delays, intervals, timers)
            • Change how \(Constants.displayName) Bar behaves
            • Customize settings for each display

            This permission stays active until removed in \(Constants.displayName)’s Automation settings.
            """
        )

        var fullText = baseText
        if let teamId {
            fullText += "\n\n" + String(localized: "Signed by: \(teamId)")
        } else {
            fullText += "\n\n" + String(localized: "Warning: This app is not code-signed.")
        }

        alert.informativeText = fullText

        alert.alertStyle = .warning
        alert.addButton(withTitle: String(localized: "Allow"))
        alert.addButton(withTitle: String(localized: "Deny"))

        let response = ask(alert)
        let approved = response == .alertFirstButtonReturn

        if approved {
            diagLog.info("Settings URI: User authorized \(bundleId) (team: \(teamId ?? "unsigned"))")
            addToWhitelist(bundleId: bundleId, teamIdentifier: teamId, codeHash: teamId == nil ? sender.codeHash : nil)
        } else {
            diagLog.info("Settings URI: User denied \(bundleId)")
        }

        return approved
    }

    /// Adds a bundle ID to the whitelist, pinned to a team or, for code without a team, a code hash.
    /// Approving an app that is already listed replaces the identity it was pinned to.
    static func addToWhitelist(bundleId: String, teamIdentifier: String? = nil, codeHash: String? = nil) {
        var whitelist = Defaults.stringArray(forKey: .settingsURIWhitelist) ?? []
        let isListed = whitelist.contains(bundleId)
        guard !isListed || teamIdentifier != nil || codeHash != nil else { return }

        if !isListed {
            whitelist.append(bundleId)
            Defaults.set(whitelist, forKey: .settingsURIWhitelist)
        }

        var identities = loadIdentityMap(.settingsURISigningIdentities)
        identities[bundleId] = teamIdentifier
        saveIdentityMap(identities, key: .settingsURISigningIdentities)

        var codeHashes = loadIdentityMap(.settingsURICodeHashes)
        codeHashes[bundleId] = teamIdentifier == nil ? codeHash : nil
        saveIdentityMap(codeHashes, key: .settingsURICodeHashes)

        diagLog.info("Settings URI: Added \(bundleId) to whitelist (team: \(teamIdentifier ?? "unsigned"))")
        NotificationCenter.default.post(name: .settingsURIWhitelistDidChange, object: nil)
    }

    /// Removes a bundle ID from the whitelist.
    static func removeFromWhitelist(bundleId: String) {
        var whitelist = Defaults.stringArray(forKey: .settingsURIWhitelist) ?? []
        whitelist.removeAll { $0 == bundleId }
        Defaults.set(whitelist, forKey: .settingsURIWhitelist)

        var identities = loadIdentityMap(.settingsURISigningIdentities)
        identities.removeValue(forKey: bundleId)
        saveIdentityMap(identities, key: .settingsURISigningIdentities)

        var codeHashes = loadIdentityMap(.settingsURICodeHashes)
        codeHashes.removeValue(forKey: bundleId)
        saveIdentityMap(codeHashes, key: .settingsURICodeHashes)

        diagLog.info("Settings URI: Removed \(bundleId) from whitelist")
        NotificationCenter.default.post(name: .settingsURIWhitelistDidChange, object: nil)
    }

    static func getAppName(for bundleId: String) -> String? {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId).first {
            return app.localizedName
        }

        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId),
           let bundle = Bundle(url: url)
        {
            return bundle.object(forInfoDictionaryKey: kCFBundleNameKey as String) as? String
        }

        return nil
    }

    static func getAppIcon(for bundleId: String) -> NSImage? {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        return nil
    }
}
