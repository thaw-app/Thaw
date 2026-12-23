//
//  SettingsURISender.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Algorithms
import AppKit
import MenuBarModel
import Security

/// The app that sent a thaw:// Apple Event, identified by its own validated code signature
/// so another app can't borrow a grant by claiming the same bundle ID.
nonisolated struct SettingsURISender: Equatable, Sendable {
    let bundleIdentifier: String

    /// The signing team, or nil for code signed without one.
    let teamIdentifier: String?

    /// The code directory hash in hex, which pins a sender that has no team.
    let codeHash: String?

    /// The name from the sender's own signed Info.plist, or its bundle identifier when that has none.
    let displayName: String

    init(bundleIdentifier: String, teamIdentifier: String?, codeHash: String?, displayName: String? = nil) {
        self.bundleIdentifier = bundleIdentifier
        self.teamIdentifier = teamIdentifier
        self.codeHash = codeHash
        self.displayName = displayName ?? bundleIdentifier
    }

    /// The sender of event, or nil when its code can't be found or validated.
    static func identify(from event: NSAppleEventDescriptor) -> SettingsURISender? {
        guestAttributes(of: event).flatMap(identify(guestAttributes:))
    }

    /// What finds the code of the app that sent event: its audit token, or its PID when the
    /// event has no token. Nil when the event names no sender.
    static func guestAttributes(of event: NSAppleEventDescriptor) -> [CFString: Any]? {
        if let token = event.attributeDescriptor(forKeyword: AEKeyword(keySenderAuditTokenAttr))?.data, token.count == MemoryLayout<audit_token_t>.size {
            return [kSecGuestAttributeAudit: token]
        }
        guard let pid = senderPID(from: event) else { return nil }
        return [kSecGuestAttributePid: NSNumber(value: pid)]
    }

    /// The bundle identifier from the signed Info.plist, or the signing identifier for code
    /// without one, along with the team, code hash and the name the signed Info.plist gives.
    /// The team is kept only when teamIsAnchored: any signer can write a team into the code directory.
    static func identity(fromSigningInfo info: [String: Any], teamIsAnchored: Bool = false) -> SettingsURISender? {
        let plist = info[kSecCodeInfoPList as String] as? [String: Any]
        let plistIdentifier = (plist?["CFBundleIdentifier"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let signingIdentifier = (info[kSecCodeInfoIdentifier as String] as? String).flatMap { $0.isEmpty ? nil : $0 }
        guard let bundleIdentifier = plistIdentifier ?? signingIdentifier else {
            return nil
        }
        let team = teamIsAnchored ? CodeSignature.teamIdentifier(in: info) : nil
        let hash = (info[kSecCodeInfoUnique as String] as? Data).flatMap { $0.isEmpty ? nil : hexString($0) }
        let name = ["CFBundleDisplayName", "CFBundleName"].firstNonNil { key in
            (plist?[key] as? String).flatMap { $0.isEmpty ? nil : $0 }
        }
        return SettingsURISender(bundleIdentifier: bundleIdentifier, teamIdentifier: team, codeHash: hash, displayName: name)
    }

    /// Whether this sender is the one a stored grant was made for. A grant with a team needs that
    /// team; a grant without one needs a sender without a team and the same code hash.
    func matchesGrant(storedTeamIdentifier: String?, storedCodeHash: String?) -> Bool {
        if let storedTeamIdentifier {
            return teamIdentifier == storedTeamIdentifier
        }
        guard teamIdentifier == nil, let storedCodeHash, let codeHash else {
            return false
        }
        return codeHash.caseInsensitiveCompare(storedCodeHash) == .orderedSame
    }

    static func hexString(_ data: Data) -> String {
        data.map { String(format: "%02x", $0) }.joined()
    }

    static func identify(guestAttributes: [CFString: Any]) -> SettingsURISender? {
        var code: SecCode?
        guard SecCodeCopyGuestWithAttributes(nil, guestAttributes as CFDictionary, [], &code) == errSecSuccess, let code, SecCodeCheckValidity(code, [], nil) == errSecSuccess
        else {
            return nil
        }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else {
            return nil
        }
        return identity(of: CodeSignature(staticCode: staticCode)) { CodeSignature.isRunning(code, anchoredTo: $0) }
    }

    /// The identity in the validated signature of the app at url, for an app the user picks by hand.
    static func identify(appAt url: URL) -> SettingsURISender? {
        guard let signature = try? CodeSignature(appAt: url), signature.isValid() else {
            return nil
        }
        return identity(of: signature, isAnchored: signature.isAnchored(toTeam:))
    }

    /// The identity of the app at url, read from its running processes when they all have the same one and url
    /// still holds their code. An app can run a second copy of itself, such as for its settings window. Validating the app on disk reads all of it, which is too slow to repeat for every response.
    static func identify(
        runningAppAt url: URL,
        processes: (URL) -> [pid_t] = runningProcesses(ofAppAt:)
    ) -> SettingsURISender? {
        let senders = processes(url).map { identify(guestAttributes: [kSecGuestAttributePid: NSNumber(value: $0)]) }
        guard let sender = senders.first ?? nil, senders.allSatisfy({ $0 == sender }),
              let codeHash = sender.codeHash, holdsCode(withHash: codeHash, at: url)
        else {
            return identify(appAt: url)
        }
        return sender
    }

    /// Whether the code at url is signed with this hash. An app can be swapped on disk while it runs, and a
    /// response opens whatever is on disk. macOS won't run an executable that doesn't match its signature, so
    /// this leaves the executable and the resources unread, which would take too long for every response.
    static func holdsCode(withHash codeHash: String, at url: URL) -> Bool {
        guard let signature = try? CodeSignature(appAt: url),
              signature.isValid(flags: SecCSFlags(rawValue: kSecCSDoNotValidateExecutable | kSecCSDoNotValidateResources)),
              let info = try? signature.signingInformation()
        else {
            return false
        }
        return identity(fromSigningInfo: info)?.codeHash == codeHash
    }

    private static func runningProcesses(ofAppAt url: URL) -> [pid_t] {
        let path = url.resolvingSymlinksInPath().path
        return NSWorkspace.shared.runningApplications
            .filter { $0.bundleURL?.resolvingSymlinksInPath().path == path }
            .map(\.processIdentifier)
    }

    private static func identity(of signature: CodeSignature, isAnchored: (String) -> Bool) -> SettingsURISender? {
        guard let info = try? signature.signingInformation() else {
            return nil
        }
        let anchored = CodeSignature.teamIdentifier(in: info).map(isAnchored) ?? false
        return identity(fromSigningInfo: info, teamIsAnchored: anchored)
    }

    /// macOS 26 stores the sender PID as a UInt32 on arm64, so any integer type is read raw.
    private static func senderPID(from event: NSAppleEventDescriptor) -> pid_t? {
        event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr)).flatMap(pid(fromSenderDescriptor:))
    }

    /// The PID in a sender PID attribute, read raw from any integer type; nil when it isn't positive.
    static func pid(fromSenderDescriptor descriptor: NSAppleEventDescriptor) -> pid_t? {
        let integerTypes: Set<OSType> = [typeSInt16, typeSInt32, typeSInt64, typeUInt16, typeUInt32, typeUInt64]
        var pid: pid_t = 0
        if integerTypes.contains(descriptor.descriptorType) {
            let data = descriptor.data
            let copyCount = min(data.count, MemoryLayout<pid_t>.size)
            data.withUnsafeBytes { source in
                withUnsafeMutableBytes(of: &pid) { destination in
                    guard let sourceAddress = source.baseAddress, let destinationAddress = destination.baseAddress else {
                        return
                    }
                    memcpy(destinationAddress, sourceAddress, copyCount)
                }
            }
        } else {
            pid = descriptor.int32Value
        }
        return pid > 0 ? pid : nil
    }
}
