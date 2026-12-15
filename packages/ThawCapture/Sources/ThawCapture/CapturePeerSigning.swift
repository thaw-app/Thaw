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

    /// Whether macOS was started with code signing enforcement off, which the amfi_get_out_of_my_way boot argument does.
    /// Running code then carries no team, so the same-team check fails on both ends and the link never opens.
    public static let enforcementIsOff: Bool = {
        let isOff = bootArgumentsTurnEnforcementOff(kernelString("kern.bootargs"))
        if isOff {
            ScreenCapture.diagLog.notice("Code signing enforcement is off (amfi_get_out_of_my_way): capturing in the app, not through MenuBarCaptureService")
        }
        return isOff
    }()

    static func bootArgumentsTurnEnforcementOff(_ arguments: String) -> Bool {
        arguments.split { $0 == " " || $0 == "\t" }.contains { argument in
            let parts = argument.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts[0] == "amfi_get_out_of_my_way" else { return false }
            // A bare argument counts as set. A value the kernel would not read as a number proves nothing.
            guard parts.count == 2 else { return true }
            var value = parts[1].lowercased()
            // The kernel reads a trailing k, m or g as a multiplier, which can't make zero nonzero or the reverse.
            if let last = value.last, "kmg".contains(last) { value.removeLast() }
            let number = value.hasPrefix("0x") ? Int(value.dropFirst(2), radix: 16)
                : value.hasPrefix("0b") ? Int(value.dropFirst(2), radix: 2) : Int(value)
            return number.map { $0 != 0 } ?? false
        }
    }

    static func kernelString(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return "" }
        return String(bytes: buffer.prefix { $0 != 0 }, encoding: .utf8) ?? ""
    }

    static func codeDirectoryHash(for bundleURL: URL) -> Data? {
        let info = try? CodeSignature(appAt: bundleURL).signingInformation()
        return (info?[kSecCodeInfoUnique as String] as? Data).flatMap { $0.isEmpty ? nil : $0 }
    }
}
