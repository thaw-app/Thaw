//
//  SettingsLinkTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@Suite("Settings process link")
struct SettingsLinkTests {
    @Test("A message survives being written as a line", arguments: [
        SettingsLinkMessage.show(pane: "General"),
        .show(pane: nil),
        .settingsChanged,
        .openInApp(pane: "Menu Bar Layout"),
        .openInApp(pane: "Menu Bar Layout", frame: CGRect(x: -1533, y: 129, width: 1018, height: 720)),
        .pageChanged(pane: "About"),
        .updatesState(canCheck: true, lastCheck: Date(timeIntervalSince1970: 1_800_000_000)),
        .updatesState(canCheck: false, lastCheck: nil),
        .checkForUpdates,
        .quit,
        .shownInApp,
        .status(topic: "modules", payload: Data(#"{"on":true}"#.utf8)),
        .command(name: "appearance.preview", payload: Data()),
        .storeChanged(store: "profiles"),
        .request(id: UUID(uuidString: "0B6C7E0E-5C0E-4F0F-9A51-1D2C3B4A5E6F") ?? UUID(), name: "profiles.perform", payload: Data("{}".utf8)),
        .reply(id: UUID(uuidString: "0B6C7E0E-5C0E-4F0F-9A51-1D2C3B4A5E6F") ?? UUID(), payload: Data("1".utf8), failure: nil),
        .reply(id: UUID(uuidString: "0B6C7E0E-5C0E-4F0F-9A51-1D2C3B4A5E6F") ?? UUID(), payload: nil, failure: "No such profile"),
    ])
    func roundTrip(message: SettingsLinkMessage) {
        #expect(message.line.last == 0x0A)
        #expect(SettingsLinkMessage(line: message.line.dropLast()) == message)
    }

    @Test("A line that isn't a message is dropped")
    func strayLine() {
        #expect(SettingsLinkMessage(line: Data("some log line".utf8)) == nil)
        #expect(SettingsLinkMessage(line: Data()) == nil)
    }

    @Test("Two ends of a pipe pass messages in order, and a closed pipe ends the link")
    @MainActor
    func endpoints() async {
        let toChild = Pipe()
        let fromChild = Pipe()
        var received = [SettingsLinkMessage]()
        var endpoints = [SettingsLinkEndpoint]()
        await confirmation("the child end closes") { closed in
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                endpoints.append(SettingsLinkEndpoint(
                    input: toChild.fileHandleForReading,
                    output: fromChild.fileHandleForWriting,
                    onMessage: { received.append($0) },
                    onClose: {
                        closed()
                        done.resume()
                    }
                ))
                let app = SettingsLinkEndpoint(
                    input: fromChild.fileHandleForReading,
                    output: toChild.fileHandleForWriting,
                    onMessage: { _ in }
                )
                endpoints.append(app)
                app.send(.show(pane: "About"))
                app.send(.updatesState(canCheck: true, lastCheck: nil))
                try? toChild.fileHandleForWriting.close()
            }
        }
        endpoints.forEach { $0.close() }
        #expect(received == [.show(pane: "About"), .updatesState(canCheck: true, lastCheck: nil)])
    }

    @Test("Only enabled opens of local panes use the settings process")
    func route() {
        #expect(SettingsProcessRoute.runsInOwnProcess(pane: "General", isEnabled: true))
        #expect(!SettingsProcessRoute.runsInOwnProcess(pane: "General", isEnabled: false))
        #expect(SettingsProcessRoute.runsInOwnProcess(pane: "Visibility", isEnabled: true))
    }

    @Test("The settings process doesn't draw a page the app takes over; the app draws every page")
    func drawsHere() {
        #expect(SettingsHandOver.drawsHere(.general, inSettingsProcess: true))
        #expect(SettingsHandOver.drawsHere(.menuBarLayout, inSettingsProcess: true) == SettingsProcessRoute.runsLayout())
        #expect(SettingsHandOver.drawsHere(.menuBarLayout, inSettingsProcess: false))
    }

    @Test("Every pane the settings process keeps is one of the app's panes")
    func ownProcessPanesExist() {
        #expect(SettingsProcessRoute.panes(withLayout: true).allSatisfy { SettingsNavigationIdentifier(rawValue: $0) != nil })
        #expect(SettingsProcessRoute.panes(withLayout: true).subtracting(SettingsProcessRoute.panes(withLayout: false)) == ["Menu Bar Layout"])
    }

    @Test("Layout runs in the settings process in alphas or by choice, and never with the workshop", arguments: [
        (nil, "3.1.0-alpha.2", false, true),
        (nil, "3.1.0-beta.2", false, false),
        (nil, "3.1.0", false, false),
        (true, "3.1.0", false, true),
        (false, "3.1.0-alpha.2", false, false),
        (true, "3.1.0-alpha.2", true, false),
    ] as [(Bool?, String, Bool, Bool)])
    func layoutRoute(chosen: Bool?, version: String, showsWorkshop: Bool, runs: Bool) {
        #expect(SettingsProcessRoute.runsLayout(chosen: chosen, version: version, showsWorkshop: showsWorkshop) == runs)
    }

    @Test("The launch pane follows the settings argument")
    func launchPane() {
        #expect(SettingsProcessRoute.launchPane(in: ["Thaw", "--settings", "The Lab"]) == "The Lab")
        #expect(SettingsProcessRoute.launchPane(in: ["Thaw", "--settings"]) == nil)
        #expect(SettingsProcessRoute.launchPane(in: ["Thaw"]) == nil)
    }
}
