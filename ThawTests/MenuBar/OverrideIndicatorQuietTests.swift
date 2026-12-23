//
//  OverrideIndicatorQuietTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
import Testing
@testable import Thaw

@Suite("Override indicator quiet")
struct OverrideIndicatorQuietTests {
    @Test("Candidates not on the list are appended, in order, and reported")
    func switchedOffAppends() {
        let result = OverrideIndicatorQuiet.switchedOff(current: ["b.app", "a.app"], candidates: ["c.app", "a.app", "d.app"])
        #expect(result.list == ["b.app", "a.app", "c.app", "d.app"])
        #expect(result.added == ["c.app", "d.app"])
    }

    @Test("Nothing to add leaves the list as it is")
    func switchedOffUnchanged() {
        let result = OverrideIndicatorQuiet.switchedOff(current: ["a.app"], candidates: ["a.app"])
        #expect(result.list == ["a.app"])
        #expect(result.added.isEmpty)
    }

    @Test("Restoring removes only what was added")
    func restoredRemovesAdded() {
        #expect(OverrideIndicatorQuiet.restored(current: ["user.app", "added.app", "other.app"], added: ["added.app"]) == ["user.app", "other.app"])
    }

    @Test("The switches file is read, but never through a link to it or to its folder")
    func linkedFileIsRefused() throws {
        // The temporary folder is itself behind a link, which the read would refuse.
        let temporary = try #require(realpath(NSTemporaryDirectory(), nil))
        defer { free(temporary) }
        let root = URL(fileURLWithPath: String(cString: temporary)).appending(path: UUID().uuidString)
        let folder = root.appending(path: "folder")
        let files = FileManager.default
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        let file = folder.appending(path: "switches.plist")
        try PropertyListSerialization.data(fromPropertyList: ["key": ["a.app"]], format: .binary, options: 0).write(to: file)
        #expect(OverrideIndicatorQuiet.readFile(at: file)?["key"] as? [String] == ["a.app"])

        let link = root.appending(path: "link.plist")
        try files.createSymbolicLink(at: link, withDestinationURL: file)
        #expect(OverrideIndicatorQuiet.readFile(at: link) == nil)

        let linkedFolder = root.appending(path: "linked")
        try files.createSymbolicLink(at: linkedFolder, withDestinationURL: folder)
        #expect(OverrideIndicatorQuiet.readFile(at: linkedFolder.appending(path: "switches.plist")) == nil)
    }

    @Test("A pass writes the missing apps and journals them; restoring takes them back out")
    @MainActor
    func passAndRestore() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let (list, candidates) = (scratch.list, scratch.candidates)
        list.value = ["user.app"]
        candidates.value = ["user.app", "new.app"]
        let quieter = scratch.quieter()
        quieter.start()
        #expect(await quieter.pass() == 1)
        #expect(list.value == ["user.app", "new.app"])
        #expect(quieter.journal == ["new.app"])

        // The start's own pass is queued behind that one; this waits it out before the candidates change.
        await quieter.pass()
        candidates.value.insert("later.app")
        #expect(await quieter.pass() == 1)
        #expect(list.value == ["user.app", "new.app", "later.app"])
        #expect(quieter.journal == ["later.app", "new.app"])

        quieter.stop(restoring: false)
        #expect(await quieter.restore() == 2)
        #expect(list.value == ["user.app"])
        #expect(quieter.journal.isEmpty)
    }

    @Test("A change notification for the list this quieter wrote is its own echo; any other list is a flip")
    @MainActor
    func echoOfOwnWrite() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let list = scratch.list
        let quieter = scratch.quieter()
        #expect(quieter.isEchoOfOwnWrite() == false)
        quieter.start()
        #expect(await quieter.pass() == 1)
        #expect(quieter.isEchoOfOwnWrite() == true)
        list.value = []
        #expect(quieter.isEchoOfOwnWrite() == false)
        quieter.stop(restoring: false)
    }

    @Test("The indicator's items are known by the agent's bundle identifier")
    func indicatorItem() {
        #expect(OverrideIndicatorQuiet.isIndicatorItem(namespace: "com.apple.accessibility.AXVisualSupportAgent", bundleIdentifier: nil))
        #expect(OverrideIndicatorQuiet.isIndicatorItem(namespace: "null", bundleIdentifier: "com.apple.accessibility.AXVisualSupportAgent"))
        #expect(!OverrideIndicatorQuiet.isIndicatorItem(namespace: "com.example.app", bundleIdentifier: "com.example.app"))
    }

    @Test("A write that fails journals nothing, unless the entry is on the list after all")
    @MainActor
    func failedWriteJournalsOnlyWhatLanded() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let quieter = scratch.quieter()
        quieter.start()
        defer { quieter.stop(restoring: false) }
        scratch.writes.value = false
        #expect(await quieter.pass() == 0)
        #expect(quieter.journal.isEmpty)

        scratch.landsAnyway.value = true
        #expect(await quieter.pass() == 0)
        #expect(quieter.journal == ["a.app"])
    }

    @Test("The journal names an app before its switch is written, so a quit in between loses no record")
    @MainActor
    func journaledBeforeTheWrite() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let quieter = scratch.quieter()
        quieter.start()
        defer { quieter.stop(restoring: false) }
        #expect(await quieter.pass() == 1)
        #expect(scratch.journalAtWrite.value == ["a.app"])
    }

    @Test("A stored choice without the go-ahead switches nothing off and reads as off at launch")
    @MainActor
    func storedChoiceAloneArmsNothing() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        scratch.consent.value = false
        scratch.defaults.set(true, forKey: OverrideIndicatorQuieter.chosenKey)
        let quieter = scratch.quieter()
        #expect(!quieter.resume())
        #expect(!quieter.isRunning)
        quieter.start()
        defer { quieter.stop(restoring: false) }
        #expect(await quieter.pass() == 0)
        #expect(scratch.writeCalls.value == 0)

        scratch.consent.value = true
        quieter.stop(restoring: false)
        #expect(quieter.resume())
        #expect(quieter.isRunning)
    }

    @Test("The switch records the go-ahead before the first write, and takes it back when turned off")
    @MainActor
    func theSwitchRecordsAndWithdrawsTheGoAhead() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        scratch.consent.value = false
        let quieter = scratch.quieter()
        let putBacks = Box(0)
        quieter.putBack = { putBacks.value += 1 }

        quieter.choose(true)
        try await scratch.wait { scratch.list.value == ["a.app"] }
        #expect(scratch.events.value == ["go-ahead on", "list"])

        quieter.choose(false)
        try await scratch.wait { !scratch.consent.value }
        #expect(scratch.list.value.isEmpty)
        #expect(putBacks.value == 1)
        #expect(!scratch.defaults.bool(forKey: OverrideIndicatorQuieter.chosenKey))
    }

    @Test("The icon's section is noted once, before its first move, and forgotten when handed over")
    @MainActor
    func sectionBeforeIsNotedOnce() throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let sections = scratch.quieter().sectionsBefore
        sections.note(.visible, of: "indicator")
        sections.note(.hidden, of: "indicator")
        #expect(sections.take() == ["indicator": .visible])
        #expect(sections.take().isEmpty)
    }

    @Test("Without Full Disk Access the setting alone switches nothing off")
    @MainActor
    func noAccessWritesNothing() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let quieter = scratch.quieter(hasAccess: false)
        quieter.start()
        defer { quieter.stop(restoring: false) }
        #expect(await quieter.pass() == 0)
        #expect(scratch.list.value.isEmpty)
    }

    @Test("The picked file or Full Disk Access is enough to write the switches; neither is not")
    @MainActor
    func eitherGrantWritesTheSwitches() throws {
        let scratch = FileManager.default.temporaryDirectory.appending(path: "OverrideIndicatorGrant.\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
        let suite = scratch.appending(path: "defaults").path
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            UserDefaults.standard.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: scratch)
        }
        let file = scratch.appending(path: "switches.plist")
        try #require(NSDictionary(dictionary: [:]).write(to: file, atomically: true))
        let picked = PickedFileAccess(fileURL: file, bookmarkKey: "bookmark", title: "", message: "", prompt: "", defaults: defaults)

        #expect(!OverrideIndicatorQuiet.canWriteSwitches(file: picked, hasFullDiskAccess: { false }))
        #expect(OverrideIndicatorQuiet.canWriteSwitches(file: picked, hasFullDiskAccess: { true }))
        defaults.set(try (try? file.bookmarkData(options: [.withSecurityScope])) ?? file.bookmarkData(), forKey: "bookmark")
        #expect(OverrideIndicatorQuiet.canWriteSwitches(file: picked, hasFullDiskAccess: { false }))
    }

    @Test("A pass asked of a stopped quieter switches nothing off")
    @MainActor
    func stoppedQuieterPassesNothing() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let quieter = scratch.quieter()
        #expect(await quieter.pass() == 0)
        quieter.start()
        quieter.stop(restoring: false)
        #expect(await quieter.pass() == 0)
        #expect(scratch.writeCalls.value == 0)
        #expect(quieter.journal.isEmpty)
    }

    @Test("The settings process stores the choice and leaves the switches to the app")
    @MainActor
    func settingsProcessKeepsNoSwitches() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let quieter = scratch.quieter(keepsSwitches: false)
        quieter.start()
        #expect(!quieter.isRunning)
        await quieter.restore()
        #expect(scratch.writeCalls.value == 0)
    }

    @Test("A pass queued by a run that was stopped in the same turn writes nothing")
    @MainActor
    func stoppedRunDropsItsQueuedPass() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let quieter = scratch.quieter()
        quieter.start()
        quieter.stop(restoring: true)
        // The start's pass and the stop's restore are queued by now; a restore queued here returns after both.
        await quieter.restore()
        #expect(scratch.writeCalls.value == 0)
        #expect(quieter.journal.isEmpty)
    }

    @Test("A restore that could not write keeps its journal and goes through when retried")
    @MainActor
    func failedRestoreIsRetried() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        let quieter = scratch.quieter()
        quieter.start()
        #expect(await quieter.pass() == 1)
        quieter.stop(restoring: false)
        scratch.writes.value = false
        #expect(await quieter.restore() == 0)
        #expect(quieter.journal == ["a.app"])

        scratch.writes.value = true
        quieter.retryPendingRestore()
        try await scratch.wait { quieter.journal.isEmpty }
        #expect(scratch.list.value.isEmpty)
    }

    @Test("A pass with nothing to write leaves the forced rehide a start asked for")
    @MainActor
    func unforcedRehideKeepsTheForcedOne() async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        scratch.list.value = ["a.app"]
        let quieter = scratch.quieter(rehideDelay: .milliseconds(20))
        let rehides = Box<[Bool]>([])
        quieter.rehide = { rehides.value.append($0) }
        quieter.start()
        #expect(await quieter.pass() == 0)
        try await scratch.wait { !rehides.value.isEmpty }
        quieter.stop(restoring: false)
        #expect(rehides.value.first == true)
    }

    @Test("Turning it on moves the icon only once the go-ahead is on record and the switches can be written", arguments: [
        (true, true), (false, true), (true, false),
    ])
    @MainActor
    func firstRehideNeedsGoAheadAndAccess(consentIsRecorded: Bool, hasAccess: Bool) async throws {
        let scratch = try Scratch()
        defer { scratch.remove() }
        scratch.consent.value = false
        scratch.recordsConsent.value = consentIsRecorded
        let quieter = scratch.quieter(hasAccess: hasAccess, rehideDelay: .milliseconds(1))
        let rehides = Box<[Bool]>([])
        quieter.rehide = { rehides.value.append($0) }
        quieter.choose(true)
        defer { quieter.stop(restoring: false) }

        if consentIsRecorded, hasAccess {
            try await scratch.wait { !rehides.value.isEmpty }
            #expect(rehides.value.first == true)
        } else {
            try await scratch.wait { !consentIsRecorded || scratch.consent.value }
            try await Task.sleep(for: .milliseconds(100))
            #expect(rehides.value.isEmpty)
            #expect(scratch.writeCalls.value == 0)
        }
    }

    /// A quieter over a list the test owns, with one candidate, a.app, and the go-ahead on record.
    @MainActor
    private final class Scratch {
        let list = Box<[String]>([])
        let candidates = Box<Set<String>>(["a.app"])
        let writes = Box(true)
        /// A write that reports failure changes the list all the same.
        let landsAnyway = Box(false)
        let writeCalls = Box(0)
        let consent = Box(true)
        /// Whether a write of the go-ahead goes through.
        let recordsConsent = Box(true)
        /// The journal as the last list write found it.
        let journalAtWrite = Box<[String]>([])
        /// The writes, in order: "list", "go-ahead on", "go-ahead off".
        let events = Box<[String]>([])
        private let name = ScratchDefaults.name("OverrideIndicatorQuietTests")
        let defaults: UserDefaults

        init() throws {
            defaults = try #require(UserDefaults(suiteName: name))
        }

        func quieter(
            hasAccess: Bool = true,
            rehideDelay: Duration = OverrideIndicatorQuieter.rehideDelay,
            keepsSwitches: Bool = true
        ) -> OverrideIndicatorQuieter {
            OverrideIndicatorQuieter(
                defaults: defaults,
                readList: { [list] in list.value },
                writeList: { [list, writes, landsAnyway, writeCalls, journalAtWrite, events, defaults] in
                    writeCalls.value += 1
                    journalAtWrite.value = defaults.stringArray(forKey: OverrideIndicatorQuieter.journalKey) ?? []
                    if writes.value || landsAnyway.value {
                        list.value = $0
                        events.value.append("list")
                    }
                    return writes.value
                },
                candidates: { [candidates] in candidates.value },
                hasAccess: { hasAccess },
                hasConsent: { [consent] in consent.value },
                writeConsent: { [consent, recordsConsent, events] in
                    guard recordsConsent.value else { return false }
                    consent.value = $0
                    events.value.append($0 ? "go-ahead on" : "go-ahead off")
                    return true
                },
                rehideDelay: rehideDelay,
                keepsSwitches: keepsSwitches,
                // An app launched or a permission granted during a test would run a pass of its own.
                watchesSystem: false
            )
        }

        /// Waits for work the quieter queued on its own, which a test cannot await.
        func wait(until done: () async -> Bool) async throws {
            for _ in 0 ..< 200 {
                if await done() { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            Issue.record("the quieter did not get there within two seconds")
        }

        func remove() {
            ScratchDefaults.remove(name)
        }
    }

    /// A value the test's closures can change.
    private final class Box<Value>: @unchecked Sendable {
        var value: Value
        init(_ value: Value) { self.value = value }
    }
}
