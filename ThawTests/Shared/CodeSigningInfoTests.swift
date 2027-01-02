//
//  CodeSigningInfoTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Testing
@testable import Thaw

/// Covers CodeSigningInfo.processTeamIdentifier, the value both the XPC
/// service's Listener and the app's MenuBarItemServiceConnection consult
/// to decide whether a same-team peer requirement can ever be satisfied.
///
/// The identifier depends on how the binary was signed (Developer ID reports
/// a team, an ad-hoc CI build reports nil), so the assertions cover what
/// holds either way: no trap, stable reads, and never an empty or malformed
/// team string.
@Suite("Process code-signing identity")
struct CodeSigningInfoTests {
    @Test("Resolving the team identifier does not trap")
    func lookupSucceeds() {
        // The whole chain is SecCode C API with several failure points, each
        // of which must degrade to nil rather than crash.
        _ = CodeSigningInfo.processTeamIdentifier
    }

    @Test("The team identifier is resolved once and stays stable")
    func valueIsStableAcrossReads() {
        // Callers read this on every connection attempt, so a value that
        // changed between reads would make peer validation nondeterministic.
        let first = CodeSigningInfo.processTeamIdentifier

        #expect(CodeSigningInfo.processTeamIdentifier == first)
        #expect(CodeSigningInfo.processTeamIdentifier == first)
    }

    @Test("A resolved team identifier is never empty or malformed")
    func resolvedIdentifierIsWellFormed() {
        guard let team = CodeSigningInfo.processTeamIdentifier else {
            // Ad-hoc signed (the CI case). Absence is a supported outcome:
            // it tells callers the same-team requirement is unsatisfiable.
            return
        }

        #expect(!team.isEmpty)
        // Apple team identifiers are uppercase alphanumeric. An empty or
        // punctuation-bearing string would mean we read the wrong key.
        #expect(team.allSatisfy { $0.isUppercase || $0.isNumber })
    }
}

@Suite("AMFI boot argument detection")
struct AMFIEnforcementDetectionTests {
    @Test("Detects nonzero amfi_get_out_of_my_way values")
    func detectsNonzeroValues() {
        #expect(CodeSigningInfo.bootArgumentsTurnEnforcementOff(
            "nvfb=1 amfi_get_out_of_my_way=0x1 amfi=0x80 ipc_control_port_options=0"
        ))
        #expect(CodeSigningInfo.bootArgumentsTurnEnforcementOff("amfi_get_out_of_my_way=1"))
        #expect(CodeSigningInfo.bootArgumentsTurnEnforcementOff("amfi_get_out_of_my_way"))
        #expect(CodeSigningInfo.bootArgumentsTurnEnforcementOff("amfi_get_out_of_my_way=0x10"))
        #expect(CodeSigningInfo.bootArgumentsTurnEnforcementOff("amfi_get_out_of_my_way=2k"))
    }

    @Test("Ignores zero values and unrelated arguments")
    func ignoresZeroAndUnrelatedArguments() {
        #expect(!CodeSigningInfo.bootArgumentsTurnEnforcementOff(""))
        #expect(!CodeSigningInfo.bootArgumentsTurnEnforcementOff("nvfb=1 nvaccel=1 amfi=0x80"))
        #expect(!CodeSigningInfo.bootArgumentsTurnEnforcementOff("amfi_get_out_of_my_way=0"))
        #expect(!CodeSigningInfo.bootArgumentsTurnEnforcementOff("amfi_get_out_of_my_way=0x0"))
        #expect(!CodeSigningInfo.bootArgumentsTurnEnforcementOff("amfi_get_out_of_my_way=0b0"))
        #expect(!CodeSigningInfo.bootArgumentsTurnEnforcementOff("amfi_get_out_of_my_way_zero=1"))
    }
}

@Suite("Same-team peer requirement eligibility")
struct SameTeamPeerRequirementTests {
    @Test("Requires both a team identifier and kernel enforcement")
    func requiresIdentityAndEnforcement() {
        #expect(CodeSigningInfo.canRequireSameTeamPeer(
            teamIdentifier: "456BPWQ6U5",
            enforcementIsOff: false
        ))
        #expect(!CodeSigningInfo.canRequireSameTeamPeer(
            teamIdentifier: "456BPWQ6U5",
            enforcementIsOff: true
        ))
        #expect(!CodeSigningInfo.canRequireSameTeamPeer(
            teamIdentifier: nil,
            enforcementIsOff: false
        ))
        #expect(!CodeSigningInfo.canRequireSameTeamPeer(
            teamIdentifier: nil,
            enforcementIsOff: true
        ))
    }
}
