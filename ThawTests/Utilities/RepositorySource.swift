//
//  RepositorySource.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing

/// Thaw's own source, read from the checkout the tests were built from.
enum RepositorySource {
    static var root: URL {
        // ThawTests/Utilities/<this file> -> repository root
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    static func lines(_ relativePath: String) throws -> [String] {
        let url = root.appendingPathComponent(relativePath)
        try #require(
            FileManager.default.fileExists(atPath: url.path),
            "\(relativePath) has moved; update this test to follow it"
        )
        let lines = try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n")
        try #require(!lines.isEmpty, "\(relativePath) is empty")
        return lines
    }

    /// The body of functionName, by brace count from its declaration. `guarded` names, for the failure,
    /// what a missing function leaves without a test.
    static func body(of functionName: String, in lines: [String], guarded: String) throws -> ArraySlice<String> {
        let start = try #require(
            lines.firstIndex { $0.contains("func \(functionName)(") },
            "\(functionName) no longer exists; \(guarded) needs a new test"
        )
        var depth = 0
        var sawOpeningBrace = false
        for index in start ..< lines.count {
            for character in lines[index] {
                if character == "{" {
                    depth += 1
                    sawOpeningBrace = true
                } else if character == "}" {
                    depth -= 1
                }
            }
            if sawOpeningBrace, depth == 0 {
                return lines[start ... index]
            }
        }
        Issue.record("Could not find the end of \(functionName)")
        return []
    }
}
