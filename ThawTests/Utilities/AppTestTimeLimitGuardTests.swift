//
//  AppTestTimeLimitGuardTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing

/// A time limit counts the wait for the main actor and the scratch defaults gate. On a busy runner a passing test
/// queues past it, and xcodebuild then kills the test host and starts over until the CI step runs out of time.
@Suite("App test time limit guard")
struct AppTestTimeLimitGuardTests {
    @Test("No app test sets a time limit")
    func noTimeLimits() throws {
        let trait = ".timeLimit" + "("
        let tests = RepositorySource.root.appendingPathComponent("ThawTests")
        let files = try #require(FileManager.default.enumerator(at: tests, includingPropertiesForKeys: nil))
        var scanned = 0
        var offenders = [String]()
        for case let file as URL in files where file.pathExtension == "swift" {
            scanned += 1
            if try String(contentsOf: file, encoding: .utf8).contains(trait) {
                offenders.append(file.lastPathComponent)
            }
        }
        #expect(scanned > 0)
        #expect(offenders.isEmpty, "wait on the event itself, without a limit: \(offenders.sorted())")
    }
}
