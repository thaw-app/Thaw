//
//  CodeSigningInfo.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Security

nonisolated enum CodeSigningInfo {
    /// The team identifier of the current process, or nil when signed
    /// without one (ad-hoc), in which case a same-team peer requirement can't pass.
    static let processTeamIdentifier: String? = {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        var info: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecCodeCopySigningInformation(staticCode, flags, &info) == errSecSuccess,
              let dict = info as? [String: Any]
        else {
            return nil
        }
        return dict[kSecCodeInfoTeamIdentifier as String] as? String
    }()

    /// Whether macOS was booted with AMFI code signing enforcement disabled.
    ///
    /// `amfi_get_out_of_my_way` with a nonzero value makes the kernel skip the
    /// code signing check during XPC check-in. A same-team peer requirement then
    /// fails even when both processes carry a valid Developer ID signature, so
    /// the XPC link never opens.
    static let codeSigningEnforcementIsOff: Bool = {
        bootArgumentsTurnEnforcementOff(kernelString("kern.bootargs"))
    }()

    /// Whether the kernel can enforce a same-team XPC peer requirement.
    ///
    /// False for ad-hoc builds (no team identifier) and for systems booted with
    /// `amfi_get_out_of_my_way`, where no signed peer can pass the check.
    static var canRequireSameTeamPeer: Bool {
        canRequireSameTeamPeer(
            teamIdentifier: processTeamIdentifier,
            enforcementIsOff: codeSigningEnforcementIsOff
        )
    }

    /// Pure form of `canRequireSameTeamPeer`, so all combinations of signing
    /// identity and kernel enforcement can be unit tested.
    static func canRequireSameTeamPeer(
        teamIdentifier: String?,
        enforcementIsOff: Bool
    ) -> Bool {
        teamIdentifier != nil && !enforcementIsOff
    }

    /// Parses the kernel boot arguments the same way the kernel does.
    static func bootArgumentsTurnEnforcementOff(_ arguments: String) -> Bool {
        arguments.split { $0 == " " || $0 == "\t" }.contains { argument in
            let parts = argument.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts[0] == "amfi_get_out_of_my_way" else { return false }
            // A bare argument counts as set.
            guard parts.count == 2 else { return true }
            var value = parts[1].lowercased()
            // A trailing k, m or g is a multiplier, which cannot turn zero nonzero.
            if let last = value.last, "kmg".contains(last) { value.removeLast() }
            let number = value.hasPrefix("0x") ? Int(value.dropFirst(2), radix: 16)
                : value.hasPrefix("0b") ? Int(value.dropFirst(2), radix: 2) : Int(value)
            return number.map { $0 != 0 } ?? false
        }
    }

    private static func kernelString(_ name: String) -> String {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return "" }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return "" }
        return String(bytes: buffer.prefix { $0 != 0 }, encoding: .utf8) ?? ""
    }
}
