//
//  CapturePeerSigningTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import LightweightCodeRequirements
import Testing
@testable import ThawCapture

@Suite("Capture peer signing")
struct CapturePeerSigningTests {
    @Test("The requirement identifies the specific signed executable")
    func signedBundlesHaveDistinctRequirements() throws {
        let calculator = URL(fileURLWithPath: "/System/Applications/Calculator.app")
        let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")

        let calculatorRequirement = try CapturePeerSigning.requirement(for: calculator)
        let repeatedRequirement = try CapturePeerSigning.requirement(for: calculator)
        let textEditRequirement = try CapturePeerSigning.requirement(for: textEdit)

        #expect(calculatorRequirement == repeatedRequirement)
        #expect(calculatorRequirement != textEditRequirement)
    }

    @Test("An ad-hoc signed app supplies a peer requirement")
    func adHocSignedBundleHasRequirement() throws {
        let bundle = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).app")
        let contents = bundle.appending(path: "Contents")
        let executables = contents.appending(path: "MacOS")
        try FileManager.default.createDirectory(at: executables, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: bundle) }
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: executables.appending(path: "Fixture"))

        let info = [
            "CFBundleExecutable": "Fixture",
            "CFBundleIdentifier": "com.stonerl.Thaw.CapturePeerSigningFixture",
            "CFBundlePackageType": "APPL",
        ]
        let plist = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try plist.write(to: contents.appending(path: "Info.plist"))

        let signer = Process()
        signer.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        signer.arguments = ["--force", "--sign", "-", bundle.path]
        try signer.run()
        signer.waitUntilExit()
        try #require(signer.terminationStatus == 0)

        _ = try CapturePeerSigning.requirement(for: bundle)
    }

    @Test("A missing bundle has no acceptable requirement")
    func missingBundleFails() {
        let missing = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).app")

        #expect(throws: CapturePeerSigning.Failure.self) {
            try CapturePeerSigning.requirement(for: missing)
        }
    }
}
