//
//  CodeSigningInfo.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Security

public enum CodeSigningInfo {
    /// The team identifier of the current process, or nil when signed
    /// without one (ad-hoc), in which case a same-team peer requirement can't pass.
    public static let processTeamIdentifier: String? = {
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return nil }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return nil }
        return (try? CodeSignature(staticCode: staticCode).signingInformation()).flatMap(CodeSignature.teamIdentifier(in:))
    }()
}
