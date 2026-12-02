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
    private struct Unreadable: Error {}

    @Test("A team build checks the team and the peer's identifier, a teamless one the peer's hash, and an unreadable one nothing")
    func check() {
        let hash = Data([1, 2, 3])
        #expect(CapturePeerSigning.check(teamIdentifier: "TEAM", peerIdentifier: "com.stonerl.Thaw") { hash }
            == .sameTeam(signingIdentifier: "com.stonerl.Thaw"))
        #expect(CapturePeerSigning.check(teamIdentifier: "TEAM", peerIdentifier: nil) { throw Unreadable() }
            == .sameTeam(signingIdentifier: nil))
        #expect(CapturePeerSigning.check(teamIdentifier: nil, peerIdentifier: "com.stonerl.Thaw") { hash }
            == .codeDirectoryHash(hash))
        #expect(CapturePeerSigning.check(teamIdentifier: nil, peerIdentifier: "com.stonerl.Thaw") { throw Unreadable() }
            == .unverified)
    }

    @Test("Each signed app has its own hash")
    func signedHashes() throws {
        let calculator = URL(fileURLWithPath: "/System/Applications/Calculator.app")
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
        let calculatorHash = try CapturePeerSigning.codeDirectoryHash(for: calculator)
        #expect(try CapturePeerSigning.codeDirectoryHash(for: calculator) == calculatorHash)
        #expect(try CapturePeerSigning.codeDirectoryHash(for: textEdit) != calculatorHash)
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

        #expect(try !CapturePeerSigning.codeDirectoryHash(for: bundle).isEmpty)
        #expect(throws: (any Error).self) {
            try CapturePeerSigning.codeDirectoryHash(for: bundle.appending(path: "missing.app"))
        }
    }
}
