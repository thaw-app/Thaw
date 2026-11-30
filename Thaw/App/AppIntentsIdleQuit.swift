//
//  AppIntentsIdleQuit.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Security

/// Recognizes the quit App Intents wrongly sends a Thaw signed without a team.
///
/// linkd, the App Intents daemon, quits an app 30 seconds after its last intent there when it
/// launched the app for that intent. It turns down the registration of a Thaw signed without a
/// team, as a local build is, so it treats the Thaw that login started as one it launched for
/// the Focus filter, and quits it. A team-signed Thaw that linkd did launch, after the person
/// quit it, should still go. A logout, restart or shutdown comes with a reason and still quits.
nonisolated enum AppIntentsIdleQuit {
    /// Apple's linkd, matched by its signature so no other process can pass for it.
    static let linkdRequirement = #"identifier "com.apple.linkd" and anchor apple"#

    private static let diagLog = DiagLog(category: "AppIntentsIdleQuit")

    /// Whether this Thaw's signature names no team, the only case linkd gets wrong.
    static let isSignedWithoutTeam = (try? CodeSignature(appAt: Bundle.main.bundleURL).signingInformation())
        .flatMap(CodeSignature.teamIdentifier(in:)) == nil

    /// Whether Thaw should turn down the quit event it is handling now. A refusal is logged.
    @MainActor
    static func refusesCurrentRequest(
        _ event: NSAppleEventDescriptor? = NSAppleEventManager.shared().currentAppleEvent,
        signedWithoutTeam: Bool = isSignedWithoutTeam,
        isSentByLinkd: (NSAppleEventDescriptor) -> Bool = isSentByLinkd
    ) -> Bool {
        guard signedWithoutTeam, let event, refuses(event, isSentByLinkd: isSentByLinkd) else {
            return false
        }
        diagLog.info("Refusing to quit \(QuitRequestSource.current()): linkd takes a Thaw signed without a team for one it launched")
        return true
    }

    /// Whether event is a quit from linkd that gives no reason.
    static func refuses(
        _ event: NSAppleEventDescriptor,
        isSentByLinkd: (NSAppleEventDescriptor) -> Bool = isSentByLinkd
    ) -> Bool {
        event.eventClass == AEEventClass(kCoreEventClass)
            && event.eventID == AEEventID(kAEQuitApplication)
            && event.paramDescriptor(forKeyword: AEKeyword(kAEQuitReason)) == nil
            && isSentByLinkd(event)
    }

    /// Whether the app that sent event is linkd. False when the event names no sender.
    static func isSentByLinkd(_ event: NSAppleEventDescriptor) -> Bool {
        SettingsURISender.guestAttributes(of: event).map(isLinkd(guestAttributes:)) ?? false
    }

    /// Whether the running code these attributes find has linkd's signature.
    static func isLinkd(guestAttributes: [CFString: Any]) -> Bool {
        var code: SecCode?
        var requirement: SecRequirement?
        guard SecCodeCopyGuestWithAttributes(nil, guestAttributes as CFDictionary, [], &code) == errSecSuccess,
              let code,
              SecRequirementCreateWithString(linkdRequirement as CFString, [], &requirement) == errSecSuccess,
              let requirement
        else {
            return false
        }
        return SecCodeCheckValidity(code, [], requirement) == errSecSuccess
    }
}
