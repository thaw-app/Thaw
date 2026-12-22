//
//  CustomItemActionResolverTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@MainActor
@Suite("Running the user's own items' actions")
struct CustomItemActionResolverTests {
    private static let mailURL = URL(filePath: "/System/Applications/Mail.app")

    /// Knows only Mail by bundle, and only the paths it is given.
    private func resolver(existing: Set<String> = []) -> CustomItemActionResolver {
        CustomItemActionResolver(
            applicationURL: { $0 == "com.apple.mail" ? Self.mailURL : nil },
            fileExists: { existing.contains($0) }
        )
    }

    @Test("A Shortcut runs by its whole name, and one that starts with a hyphen isn't read as an option")
    func shortcutArguments() {
        #expect(CustomItemActionResolver.shortcutArguments(named: " A & B / é ") == ["run", "--", "A & B / é"])
        #expect(CustomItemActionResolver.shortcutArguments(named: "-h") == ["run", "--", "-h"])
        #expect(CustomItemActionResolver.shortcutArguments(named: "  ") == nil)
    }

    @Test("An app is found by its bundle identifier first, then where it was picked")
    func apps() {
        let found = CustomItemAction(kind: .app, target: "com.apple.mail", path: "/Old/Mail.app")
        #expect(resolver().target(for: found) == .application(Self.mailURL))

        let moved = CustomItemAction(kind: .app, target: "com.example.gone", path: "/Applications/Tool.app")
        #expect(resolver(existing: ["/Applications/Tool.app"]).target(for: moved) == .application(URL(filePath: "/Applications/Tool.app")))
        #expect(resolver().target(for: moved) == nil, "an app that is nowhere opens nothing")
        #expect(resolver().application(for: found) == Self.mailURL)
        #expect(resolver().application(for: CustomItemAction(kind: .file, target: "/tmp")) == nil)
    }

    @Test("A file or folder opens only while it is there")
    func files() {
        let notes = CustomItemAction(kind: .file, target: "/Users/me/Notes")
        #expect(resolver(existing: ["/Users/me/Notes"]).target(for: notes) == .url(URL(filePath: "/Users/me/Notes")))
        #expect(resolver().target(for: notes) == nil)
    }

    @Test("Any link with a scheme opens, so apps' own links work; text without one doesn't")
    func links() throws {
        let deepLink = CustomItemAction(kind: .link, target: " example-app://add?title=Milk ")
        #expect(try resolver().target(for: deepLink) == .url(#require(URL(string: "example-app://add?title=Milk"))))
        #expect(resolver().target(for: CustomItemAction(kind: .link, target: "example.com")) == nil)
    }

    @Test("The runner opens apps as apps, links and files as links, runs Shortcuts with the tool, and says when nothing ran")
    func runner() throws {
        var openedApps: [URL] = []
        var opened: [URL] = []
        var shortcuts: [[String]] = []
        var toolStarts = true
        let runner = CustomItemActionRunner(
            resolver: resolver(),
            openApplication: { openedApps.append($0) },
            open: { opened.append($0) },
            runShortcut: { shortcuts.append($0); return toolStarts }
        )

        #expect(runner.run(CustomItemAction(kind: .app, target: "com.apple.mail")))
        #expect(runner.run(CustomItemAction(kind: .link, target: "https://example.com")))
        #expect(runner.run(CustomItemAction(kind: .shortcut, target: "Log Water")))
        #expect(!runner.run(CustomItemAction(kind: .file, target: "/missing")))
        toolStarts = false
        #expect(!runner.run(CustomItemAction(kind: .shortcut, target: "Log Water")), "a tool that can't start ran nothing")

        #expect(openedApps == [Self.mailURL])
        #expect(try opened == [#require(URL(string: "https://example.com"))])
        #expect(shortcuts == [["run", "--", "Log Water"], ["run", "--", "Log Water"]])
    }
}
