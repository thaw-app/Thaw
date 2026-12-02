//
//  CapturePeerSigning.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import LightweightCodeRequirements
import MenuBarModel
import Security
import XPC

/// How Thaw and its capture helper check the process on the other end of the link.
public enum CapturePeerSigning {
    /// What the other end must be.
    enum Check: Equatable {
        /// Signed by this build's team, as the bundled peer.
        case sameTeam(signingIdentifier: String?)
        /// A build without a team: the executable in the bundled peer, byte for byte.
        case codeDirectoryHash(Data)
        /// No check can be built from this build's signature, so the link stays closed.
        case unavailable
    }

    /// The team comes from this process's own signature, so a peer can't supply the identity it is checked against.
    static func check(teamIdentifier: String?, peerIdentifier: String?, peerHash: () -> Data?) -> Check {
        if teamIdentifier != nil {
            return .sameTeam(signingIdentifier: peerIdentifier)
        }
        guard let hash = peerHash() else {
            return .unavailable
        }
        return .codeDirectoryHash(hash)
    }

    /// The requirement for the peer bundled at bundleURL, or nil when this build's signature can't support one.
    public static func requirement(forPeerAt bundleURL: URL) -> XPCPeerRequirement? {
        let check = check(
            teamIdentifier: CodeSigningInfo.processTeamIdentifier,
            peerIdentifier: Bundle(url: bundleURL)?.bundleIdentifier,
            peerHash: { codeDirectoryHash(for: bundleURL) }
        )
        switch check {
        case let .sameTeam(signingIdentifier):
            return .isFromSameTeam(andMatchesSigningIdentifier: signingIdentifier)
        case let .codeDirectoryHash(hash):
            return try? .codeRequirement(ProcessCodeRequirement.allOf { CodeDirectoryHash.in([hash]) })
        case .unavailable:
            return nil
        }
    }

    static func codeDirectoryHash(for bundleURL: URL) -> Data? {
        let info = try? CodeSignature(appAt: bundleURL).signingInformation()
        return (info?[kSecCodeInfoUnique as String] as? Data).flatMap { $0.isEmpty ? nil : $0 }
    }
}
