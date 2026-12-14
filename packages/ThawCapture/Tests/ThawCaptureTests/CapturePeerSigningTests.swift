//
//  CapturePeerSigningTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import ThawCapture

@Suite("Capture peer signing")
struct CapturePeerSigningTests {
    @Test("A team build checks the team and the peer's identifier, a teamless one the peer's hash, and an unreadable one nothing")
    func check() {
        let hash = Data([1, 2, 3])
        #expect(CapturePeerSigning.check(teamIdentifier: "TEAM", peerIdentifier: "com.stonerl.Thaw") { hash }
            == .sameTeam(signingIdentifier: "com.stonerl.Thaw"))
        #expect(CapturePeerSigning.check(teamIdentifier: "TEAM", peerIdentifier: nil) { nil }
            == .sameTeam(signingIdentifier: nil))
        #expect(CapturePeerSigning.check(teamIdentifier: nil, peerIdentifier: "com.stonerl.Thaw") { hash }
            == .codeDirectoryHash(hash))
        #expect(CapturePeerSigning.check(teamIdentifier: nil, peerIdentifier: "com.stonerl.Thaw") { nil }
            == .unavailable)
    }

    @Test("Only a boot argument that sets amfi_get_out_of_my_way turns enforcement off", arguments: [
        ("", false),
        ("-v keepsyms=1", false),
        ("amfi_get_out_of_my_way=0", false),
        ("amfi_get_out_of_my_way=0x0", false),
        ("not_amfi_get_out_of_my_way=1", false),
        ("amfi_get_out_of_my_way=bogus", false),
        ("amfi_get_out_of_my_way=", false),
        ("amfi_get_out_of_my_way=0b0", false),
        ("amfi_get_out_of_my_way=0b1", true),
        ("amfi_get_out_of_my_way=0m", false),
        ("amfi_get_out_of_my_way=1k", true),
        ("amfi_get_out_of_my_way=0x1G", true),
        ("-v\tamfi_get_out_of_my_way=1", true),
        ("amfi_get_out_of_my_way=1", true),
        ("-v amfi_get_out_of_my_way=0x1 keepsyms=1", true),
        ("amfi_get_out_of_my_way", true),
    ])
    func enforcement(bootArguments: String, isOff: Bool) {
        #expect(CapturePeerSigning.bootArgumentsTurnEnforcementOff(bootArguments) == isOff)
    }

    @Test("A kernel string is read whole, and an unknown one is empty")
    func kernelString() {
        #expect(CapturePeerSigning.kernelString("kern.ostype") == "Darwin")
        #expect(CapturePeerSigning.kernelString("kern.thaw-no-such-name").isEmpty)
    }

    @Test("Each signed app has its own hash")
    func signedHashes() {
        let calculator = URL(fileURLWithPath: "/System/Applications/Calculator.app")
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        let calculatorHash = CapturePeerSigning.codeDirectoryHash(for: calculator)
        #expect(calculatorHash != nil)
        #expect(CapturePeerSigning.codeDirectoryHash(for: calculator) == calculatorHash)
        #expect(CapturePeerSigning.codeDirectoryHash(for: textEdit) != calculatorHash)
    }

    @Test("An ad-hoc signed app has a hash, and a missing one has none")
    func adHocAndMissing() throws {
        let bundle = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).app")
        let executables = bundle.appending(path: "Contents/MacOS")
        try FileManager.default.createDirectory(at: executables, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: bundle) }
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: executables.appending(path: "Fixture"))
        let info = [
            "CFBundleExecutable": "Fixture",
            "CFBundleIdentifier": "com.stonerl.Thaw.CapturePeerSigningFixture",
            "CFBundlePackageType": "APPL",
        ]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: bundle.appending(path: "Contents/Info.plist"))
        let signer = Process()
        signer.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        signer.arguments = ["--force", "--sign", "-", bundle.path]
        try signer.run()
        signer.waitUntilExit()
        try #require(signer.terminationStatus == 0)

        #expect(CapturePeerSigning.codeDirectoryHash(for: bundle) != nil)
        #expect(CapturePeerSigning.codeDirectoryHash(for: bundle.appending(path: "missing.app")) == nil)
    }
}
