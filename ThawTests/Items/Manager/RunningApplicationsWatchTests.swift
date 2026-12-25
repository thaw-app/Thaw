//
//  RunningApplicationsWatchTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

private func snapshot(_ apps: [pid_t: String]) -> RunningApplicationSnapshot {
    RunningApplicationSnapshot(processIDs: Set(apps.keys), bundleIdentifiers: Set(apps.values), bundleIdentifiersByPID: apps)
}

@Suite("Which processes count as an app starting or quitting")
struct RunningApplicationRosterTests {
    private static let sync = "com.example.sync"

    /// The changes each read after the first reports, as "+pid" and "-pid".
    private func changes(_ first: [pid_t: String], _ later: [pid_t: String]...) -> [[String]] {
        var roster = RunningApplicationRoster(running: snapshot(first))
        return later.map { apps in
            let change = roster.update(to: snapshot(apps))
            return change.launched.map { "+\($0)" } + change.terminated.map { "-\($0)" }
        }
    }

    @Test("New processes count as launched and missing ones as quit, each once")
    func startsAndQuits() {
        let apps: [pid_t: String] = [2: "com.example.kept", 4: "com.example.new"]
        #expect(changes([1: "com.example.old", 2: "com.example.kept"], apps, apps) == [["+4", "-1"], []])
    }

    @Test("A copy started beside a running app that quits first goes unreported; a relaunch is reported")
    func shortLivedCopy() {
        #expect(changes([1: Self.sync], [1: Self.sync, 2: Self.sync], [1: Self.sync], [3: Self.sync]) == [[], [], ["+3", "-1"]])
    }

    @Test("The last process of an app is reported when it quits, also when it started as a second copy")
    func copyOutlivesTheOriginal() {
        #expect(changes([1: Self.sync], [1: Self.sync, 2: Self.sync], [2: Self.sync], [:]) == [[], ["-1"], ["-2"]])
    }

    @Test("Once the original quit, each remaining copy is reported")
    func severalCopies() {
        let three: [pid_t: String] = [1: Self.sync, 2: Self.sync, 3: Self.sync]
        #expect(changes([1: Self.sync], three, [2: Self.sync, 3: Self.sync], [3: Self.sync], [:]) == [[], ["-1"], ["-2"], ["-3"]])
    }
}

@MainActor
@Suite("One list of running apps for everyone")
struct RunningApplicationsTests {
    @MainActor
    private final class System {
        var apps: [pid_t: String]
        var reads = 0
        var changed: (@MainActor @Sendable () -> Void)?

        init(_ apps: [pid_t: String]) {
            self.apps = apps
        }

        func runningApplications(isRunning: @escaping (pid_t) -> Bool = { _ in true }) -> RunningApplications {
            RunningApplications(
                read: {
                    self.reads += 1
                    return (snapshot(self.apps), [:])
                },
                isRunning: isRunning,
                observe: { handler in
                    self.changed = handler
                    return nil
                }
            )
        }
    }

    @Test("The apps are read again only after a change, and are current when a watch hears of it")
    func readsOnChange() {
        let system = System([1: "com.example.first"])
        let applications = system.runningApplications()
        var heard: [Set<String>] = []
        let watch = RunningApplicationsWatch(in: applications) { _ in heard.append(applications.current.bundleIdentifiers) }

        #expect(applications.current.bundleIdentifiers == ["com.example.first"])
        #expect(applications.current.processIDs(ofApps: ["com.example.first", "com.example.second"]) == [1])
        #expect(system.reads == 1)

        system.apps = [2: "com.example.second"]
        system.changed?()
        #expect(applications.current.bundleIdentifiers == ["com.example.second"])
        #expect(heard == [["com.example.second"]])
        #expect(system.reads == 2)
        withExtendedLifetime(watch) {}
    }

    @Test("A watch that is let go hears nothing more")
    func releasedWatch() {
        let system = System([:])
        let applications = system.runningApplications()
        var calls = 0
        var watch: RunningApplicationsWatch? = RunningApplicationsWatch(in: applications) { _ in calls += 1 }
        system.apps = [1: "com.example.first"]
        system.changed?()
        #expect(calls == 1)
        #expect(watch != nil)
        watch = nil
        system.apps = [:]
        system.changed?()
        #expect(calls == 1)
    }

    @Test("An app that quit without a change to the list is noticed, and reported, when asked")
    func quitWithoutNotice() {
        let system = System([1: "com.example.first"])
        let applications = system.runningApplications { system.apps[$0] != nil }
        var calls = 0
        let watch = RunningApplicationsWatch(in: applications) { _ in calls += 1 }

        applications.readAgainIfOutdated()
        #expect(system.reads == 1)

        system.apps = [:]
        applications.readAgainIfOutdated()
        #expect(applications.current.processIDs.isEmpty)
        #expect(calls == 1)
        withExtendedLifetime(watch) {}
    }

    @Test("The live list holds this process under both reads")
    func liveReadsAgree() {
        let pid = ProcessInfo.processInfo.processIdentifier
        let applications = RunningApplications.shared
        #expect(applications.current.processIDs.contains(pid))
        #expect(RunningApplicationSnapshot.readSystem().processIDs.contains(pid))
        #expect(applications.applications.contains { $0.processIdentifier == pid })
        #expect(applications.applications(ofApps: ["com.example.never-installed"]).isEmpty)
    }
}
