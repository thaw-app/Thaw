//
//  ThawCtlTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import thawctl_cli

@Suite("thawctl argument parsing")
struct ParsingTests {
    private func query(_ args: [String]) throws -> [String: String] {
        let parsed = try #require(try parse(args))
        return Dictionary(uniqueKeysWithValues: parsed.query.map { ($0.name, $0.value ?? "") })
    }

    @Test("set takes the documented key=value form")
    func setShorthand() throws {
        let parsed = try #require(try parse(["set", "showOnHover=true"]))
        #expect(parsed.host == "set")
        #expect(try query(["set", "showOnHover=true"]) == ["key": "showOnHover", "value": "true"])
    }

    @Test("A value may itself contain an equals sign")
    func valueWithEquals() throws {
        #expect(try query(["set", "hotkey=cmd=1"]) == ["key": "hotkey", "value": "cmd=1"])
    }

    @Test("The explicit key= and value= form still works, with a display")
    func explicitForm() throws {
        #expect(try query(["set", "key=showOnHover", "value=false", "--display", "UUID-1"])
            == ["key": "showOnHover", "value": "false", "display": "UUID-1"])
    }

    @Test("set refuses a second pair and a missing value")
    func setRefusals() {
        #expect(throws: ParseError.invalidPair("b=2")) { try parse(["set", "a=1", "b=2"]) }
        #expect(throws: ParseError.missingValue(command: "set", param: "value")) { try parse(["set", "key=showOnHover"]) }
    }

    @Test("A second key or value cannot change the requested setting")
    func duplicateParameters() {
        #expect(throws: ParseError.duplicateParameter("key")) { try parse(["set", "showOnHover=true", "key=other"]) }
        #expect(throws: ParseError.duplicateParameter("value")) { try parse(["set", "showOnHover=true", "value=false"]) }
        #expect(throws: ParseError.duplicateParameter("key")) { try parse(["set", "key=showOnHover", "key=other", "value=true"]) }
        #expect(throws: ParseError.duplicateParameter("key")) { try parse(["toggle-setting", "showOnHover", "key=other"]) }
    }

    @Test("The usage error names the repeated parameter", arguments: ["key", "value"])
    func duplicateParameterError(parameter: String) {
        let error = #expect(throws: ParseError.self) {
            try parse(["set", "showOnHover=true", "\(parameter)=other"])
        }
        #expect(error?.description == "duplicate parameter: \(parameter)")
    }

    /// Malformed pairs must not be reinterpreted as a different setting assignment.
    @Test("set rejects empty names and values", arguments: [
        "=showOnHover=true", "==showOnHover=true", "=key=showOnHover", "showOnHover=", "=true", "=",
    ])
    func emptyPairComponents(argument: String) {
        #expect(throws: ParseError.invalidPair(argument)) { try parse(["set", argument]) }
    }

    @Test("A one-value command takes its value positionally, and nothing else takes an unknown pair")
    func positional() throws {
        #expect(try query(["toggle-setting", "showOnHover"]) == ["key": "showOnHover"])
        #expect(throws: ParseError.invalidPair("showOnHover=true")) { try parse(["toggle-setting", "showOnHover=true"]) }
    }

    @Test("get is refused up front, since thawctl can't receive Thaw's reply")
    func getRefused() {
        #expect(throws: ParseError.noReplyChannel) { try parse(["get", "showOnHover"]) }
        #expect(!Command.all.contains { $0.name == "get" })
    }

    @Test("Unknown flags and missing flag values keep their own errors")
    func invalidFlags() {
        #expect(throws: ParseError.unexpectedArgument("--other")) { try parse(["reveal-item", "--other", "first"]) }
        #expect(throws: ParseError.missingValue(command: "reveal-item", param: "bundle")) {
            try parse(["reveal-item", "--bundle", "--item-id", "first"])
        }
    }

    @Test("A repeated flag cannot redirect a command")
    func repeatedFlags() {
        #expect(throws: ParseError.duplicateParameter("--display")) {
            try parse(["set", "showOnHover=true", "--display", "first", "--display", "second"])
        }
        #expect(throws: ParseError.duplicateParameter("--bundle")) {
            try parse(["reveal-item", "--bundle", "com.example.first", "--bundle", "com.example.second"])
        }
        #expect(throws: ParseError.duplicateParameter("--item-id")) {
            try parse(["reveal-item", "--item-id", "first", "--item-id", "second"])
        }
    }

    @Test("reveal-item sends exactly one of --bundle and --item-id")
    func revealItemSelector() throws {
        #expect(try query(["reveal-item", "--bundle", "com.example.app"]) == ["bundle": "com.example.app"])
        #expect(try query(["reveal-item", "--item-id", "com.example.app:Item-0"]) == ["item-id": "com.example.app:Item-0"])
    }

    @Test("reveal-item refuses neither selector, both, or an empty one, as Thaw would")
    func revealItemRefusals() {
        let refusal = ParseError.needsExactlyOne(command: "reveal-item", params: ["bundle", "item-id"])
        #expect(throws: refusal) { try parse(["reveal-item"]) }
        #expect(throws: refusal) { try parse(["reveal-item", "--bundle", "com.example.app", "--item-id", "com.example.app:Item-0"]) }
        #expect(throws: refusal) { try parse(["reveal-item", "--bundle", ""]) }
        #expect(refusal.description == "reveal-item: give exactly one of --bundle or --item-id")
    }

    @Test("Help and unknown commands")
    func helpAndUnknown() throws {
        #expect(try parse([]) == nil)
        #expect(try parse(["--help"]) == nil)
        #expect(throws: ParseError.unknownCommand("frobnicate")) { try parse(["frobnicate"]) }
    }
}

@Suite("thawctl process invocation")
struct InvocationTests {
    private final class TestBundle: NSObject {}

    /// Runs only help or invalid invocations, which must exit before opening a thaw:// URL.
    private func run(_ arguments: [String]) throws -> (status: Int32, output: String, error: String) {
        let executable = Bundle(for: TestBundle.self).bundleURL
            .deletingLastPathComponent()
            .appendingPathComponent("thawctl-cli")
        try #require(FileManager.default.isExecutableFile(atPath: executable.path))
        let process = Process()
        let output = Pipe()
        let error = Pipe()
        process.executableURL = executable
        process.arguments = arguments
        process.standardOutput = output
        process.standardError = error
        try process.run()
        process.waitUntilExit()
        return (
            process.terminationStatus,
            try #require(String(bytes: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)),
            try #require(String(bytes: error.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8))
        )
    }

    /// An explicit help request is successful and writes its usage text to standard output.
    @Test("Explicit help succeeds", arguments: ["--help", "-h"])
    func helpSucceeds(argument: String) throws {
        let result = try run([argument])
        #expect(result.status == 0)
        #expect(result.output.contains("Usage: thawctl"))
        #expect(result.error.isEmpty)
    }

    /// Missing or invalid commands remain usage errors on standard error.
    @Test("Invalid invocations fail", arguments: [[], ["--unknown"], ["frobnicate"]])
    func invalidInvocations(arguments: [String]) throws {
        let result = try run(arguments)
        #expect(result.status == 64)
        #expect(result.output.isEmpty)
        #expect(result.error.contains("Usage: thawctl"))
    }
}
