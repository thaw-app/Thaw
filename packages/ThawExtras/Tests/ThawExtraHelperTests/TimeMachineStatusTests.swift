//
//  TimeMachineStatusTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Foundation
import Testing
@testable import ThawExtraHelper

@Suite("Time Machine status")
struct TimeMachineStatusTests {
    @Test("Idle output reads as not running, with no percentage")
    func idle() {
        let output = """
        Backup session status:
        {
            ClientID = "com.apple.backupd";
            Percent = "-1";
            Running = 0;
        }
        """
        #expect(TimeMachineStatus.parse(output) == .idle)
    }

    @Test("A backup in progress reads as running with its fraction done")
    func running() {
        let output = """
        Backup session status:
        {
            BackupPhase = Copying;
            ClientID = "com.apple.backupd";
            Percent = "0.42";
            Progress =     {
                Percent = "0.42";
                TimeRemaining = 120;
            };
            Running = 1;
            Stopping = 0;
        }
        """
        #expect(TimeMachineStatus.parse(output) == TimeMachineStatus(isRunning: true, fraction: 0.42))
    }

    @Test("A backup that hasn't started copying has no fraction yet")
    func preparing() {
        let output = "{\n    BackupPhase = Starting;\n    Percent = \"-1\";\n    Running = 1;\n}"
        #expect(TimeMachineStatus.parse(output) == TimeMachineStatus(isRunning: true, fraction: nil))
    }

    @Test("Empty output, from tmutil failing, reads as idle")
    func failure() {
        #expect(TimeMachineStatus.parse("") == .idle)
    }

    @Test("The stand-in shows unless Thaw hides it, and only during a backup when asked", arguments: [
        (false, false, false, true),
        (false, true, false, false),
        (false, true, true, true),
        (true, false, true, false),
        (true, true, true, false),
    ])
    func visibility(hiddenByThaw: Bool, onlyWhileBackingUp: Bool, isRunning: Bool, shows: Bool) {
        #expect(TimeMachineStatus.showsItem(hiddenByThaw: hiddenByThaw, onlyWhileBackingUp: onlyWhileBackingUp, isRunning: isRunning) == shows)
    }
}

@Suite("Time Machine latest backup")
struct TimeMachineHistoryTests {
    private let older = Date(timeIntervalSince1970: 1_700_000_000)
    private let newer = Date(timeIntervalSince1970: 1_765_000_000)

    @Test("The latest backup is the newest date on any destination")
    func newestAcrossDestinations() {
        let destinations: [[String: Any]] = [
            ["DestinationID": "A", "SnapshotDates": [older]],
            ["DestinationID": "B", "SnapshotDates": [newer, older]],
        ]
        #expect(TimeMachineHistory.parse(destinations: destinations) == TimeMachineHistory(latestBackup: newer))
    }

    @Test("A destination with no completed backup reads as no backup yet")
    func noBackupYet() throws {
        let history = try #require(TimeMachineHistory.parse(destinations: [["DestinationID": "A"]]))
        #expect(history.latestBackup == nil)
        #expect(history.menuTitle() == "No backup yet")
    }

    @Test("No destination, or settings that can't be read, give no line")
    func nothingToShow() {
        #expect(TimeMachineHistory.parse(destinations: nil) == nil)
        #expect(TimeMachineHistory.parse(destinations: [[String: Any]]()) == nil)
        #expect(TimeMachineHistory.parse(destinations: "Destinations") == nil)
    }

    @Test("The date reads relative to today")
    func relativeDate() {
        let locale = Locale(identifier: "en_US")
        let old = TimeMachineHistory(latestBackup: older).menuTitle(locale: locale)
        #expect(TimeMachineHistory(latestBackup: .now).menuTitle(locale: locale).hasPrefix("Latest backup: today at "))
        // The day depends on the time zone the tests run in.
        #expect(old.hasPrefix("Latest backup: Nov 1") && old.contains(", 2023 at "))
    }
}

@MainActor
@Suite("Time Machine icon")
struct TimeMachineIconTests {
    @Test("The spinning icon has twelve template frames of the same size")
    func frames() {
        let frames = TimeMachineExtra.spinFrames(symbolName: "clock.arrow.trianglehead.counterclockwise.rotate.90", label: "Time Machine")
        #expect(frames.count == 12)
        let allTemplates = frames.allSatisfy(\.isTemplate)
        let sizes = Set(frames.map { "\($0.size)" })
        #expect(allTemplates)
        #expect(sizes.count == 1)
    }
}

@Suite("Time Machine checks")
struct TimeMachinePollTests {
    @MainActor
    @Test("A start reaches the parent notification channel for this helper bundle")
    func backupNotification() async {
        let parent = "org.thaw.test.\(UUID().uuidString)"
        let center: NotificationCenter = DistributedNotificationCenter.default()
        let name = Notification.Name("\(parent).extra.backupStarted")
        let received = AsyncStream<Void>.makeStream()
        let token = center.addObserver(forName: name, object: nil, queue: .main) { _ in
            received.continuation.yield()
        }
        defer {
            center.removeObserver(token)
            received.continuation.finish()
        }
        TimeMachineExtra.announceBackupStart(bundle: "\(parent).extra.timemachine")
        let delivered = await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await _ in received.stream { return true }
                return false
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(5))
                return false
            }
            defer { group.cancelAll() }
            return await group.next()
        }
        #expect(delivered == true)
    }

    @MainActor
    @Test("Hidden backups announce each start once, including across a missed status read", .timeLimit(.minutes(1)))
    func backupTransitions() async throws {
        var starts = 0
        var reads = 0
        let samples = ["Running = 0;", "Running = 1;", "", "Running = 1;", "Running = 0;", "Running = 1;"]
        let extra = TimeMachineExtra(
            button: NSStatusBarButton(frame: .zero),
            symbolName: "clock",
            label: "Time Machine",
            read: {
                reads += 1
                return reads <= samples.count ? samples[reads - 1] : ""
            },
            announceStart: { starts += 1 },
            visibilityDidChange: {}
        )
        defer { extra.stop() }
        extra.setVisibility(hiddenByThaw: true, shown: false, watchingStarts: true)
        for (index, expected) in [0, 1, 1, 1, 1, 2].enumerated() {
            if index > 0 { extra.checkNow() }
            while reads <= index {
                try Task.checkCancellation()
                await Task.yield()
            }
            #expect(starts == expected)
        }
        extra.setVisibility(hiddenByThaw: true, shown: false, watchingStarts: false)
        // A check that should not have been scheduled runs only once the test yields.
        for _ in 0 ..< 5 {
            await Task.yield()
        }
        #expect(reads == 6)
    }

    @Test("Idle checks are spaced out, running ones close together")
    func intervals() {
        #expect(TimeMachineStatus.pollInterval(isRunning: false, isHiddenByThaw: false, areScreensAsleep: false) == .seconds(30))
        #expect(TimeMachineStatus.pollInterval(isRunning: true, isHiddenByThaw: false, areScreensAsleep: false) == .seconds(3))
    }

    @Test("A hidden trigger checks for starts without polling for progress", arguments: [false, true])
    func hiddenTrigger(running: Bool) {
        #expect(TimeMachineStatus.pollInterval(
            isRunning: running, isHiddenByThaw: true, areScreensAsleep: false, watchingStarts: true
        ) == .seconds(30))
        #expect(TimeMachineStatus.pollInterval(
            isRunning: running, isHiddenByThaw: true, areScreensAsleep: true, watchingStarts: true
        ) == nil)
    }

    @Test("Nothing is checked while Thaw hides the stand-in or the screens sleep", arguments: [(true, false), (false, true), (true, true)])
    func paused(hiddenByThaw: Bool, asleep: Bool) {
        #expect(TimeMachineStatus.pollInterval(isRunning: true, isHiddenByThaw: hiddenByThaw, areScreensAsleep: asleep) == nil)
    }
}

@Suite("Time Machine status read", .timeLimit(.minutes(1)))
struct TimeMachineStatusReadTests {
    @Test("A command that answers in time returns its output")
    func answersInTime() async {
        let output = await CommandOutput.output(
            of: URL(filePath: "/bin/echo"), arguments: ["Running = 0;"], timeout: .seconds(5)
        )
        #expect(output == "Running = 0;\n")
    }

    @Test("A command that hangs is ended at the timeout and reads as no output")
    func hangIsCutOff() async {
        let start = ContinuousClock.now
        let output = await CommandOutput.output(
            of: URL(filePath: "/bin/sleep"), arguments: ["30"], timeout: .milliseconds(200)
        )
        #expect(output.isEmpty)
        #expect(ContinuousClock.now - start < .seconds(10))
    }

    @Test(
        "A command that ignores SIGTERM or leaves its output open still ends near the timeout",
        arguments: ["trap '' TERM; sleep 30", "sleep 30 & echo started"]
    )
    func timeoutHolds(script: String) async {
        let start = ContinuousClock.now
        let output = await CommandOutput.output(
            of: URL(filePath: "/bin/sh"), arguments: ["-c", script], timeout: .milliseconds(200)
        )
        #expect(output.isEmpty)
        #expect(ContinuousClock.now - start < .seconds(5))
    }

    @Test("A command that can't start reads as no output")
    func missingCommand() async {
        let output = await CommandOutput.output(
            of: URL(filePath: "/nonexistent/tmutil"), arguments: [], timeout: .seconds(1)
        )
        #expect(output.isEmpty)
    }
}
