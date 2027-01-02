//
//  CardActionTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Darwin
import Synchronization
import Testing
@testable import Thwidgets

/// Offers what it is told to and writes down what is chosen, so nothing on the Mac changes.
private final class FakeActions: CardActions {
    private let offered: [CardMenuSection]
    private let measured: [CardMenuSection]
    private let works: Bool
    private let state = Mutex((searches: 0, performed: [CardAction]()))

    init(_ offered: [CardMenuSection] = [], measured: [CardMenuSection] = [], works: Bool = true) {
        self.offered = offered
        self.measured = measured
        self.works = works
    }

    var searches: Int {
        state.withLock(\.searches)
    }

    var performed: [CardAction] {
        state.withLock(\.performed)
    }

    func sections(for _: Card) async -> [CardMenuSection] {
        state.withLock { $0.searches += 1 }
        return offered
    }

    func measured(for _: Card) async -> [CardMenuSection] {
        try? await Task.sleep(for: .milliseconds(100))
        return measured
    }

    func perform(_ action: CardAction) async -> Bool {
        state.withLock { $0.performed.append(action) }
        return works
    }
}

@MainActor
struct CardActionMenuTests {
    private let mail = RunningApp(pid: 7, name: "Mail", path: "/Applications/Mail.app")

    /// A menu with a line above the actions and the settings below, as the cards have.
    private func open(_ card: Card, _ actionMenu: CardActionMenu) -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Reading", action: nil, keyEquivalent: "")
        actionMenu.prepare(menu, for: card)
        menu.addItem(withTitle: "Settings", action: nil, keyEquivalent: "")
        return menu
    }

    /// What a click does, without the running app that a menu needs to send it.
    private func choose(_ item: NSMenuItem) {
        _ = item.target?.perform(item.action, with: item)
    }

    @Test func `actions appear between the reading and the settings, and choosing one performs it`() async throws {
        let outputs = [
            CardMenuItem(title: "Speakers", isOn: true, action: .useOutput(1)),
            CardMenuItem(title: "Headset", action: .useOutput(2)),
        ]
        let actions = FakeActions([CardMenuSection(title: "Play sound through", items: outputs)])
        let actionMenu = CardActionMenu(actions: actions)
        let menu = open(.audio, actionMenu)
        #expect(menu.items.map(\.title) == ["Reading", "Settings"])
        #expect(actions.searches == 0, "a menu that is only prepared looks nothing up")

        actionMenu.open()
        try await wait { menu.numberOfItems == 6 }
        #expect(menu.items.map(\.title) == ["Reading", "", "Play sound through", "Speakers", "Headset", "Settings"])
        #expect(menu.items[3].state == .on && menu.items[4].state == .off)
        choose(menu.items[4])
        try await wait { actions.performed == [.useOutput(2)] }
    }

    @Test func `quitting an app takes a second menu, and measuring says so meanwhile`() async throws {
        let actions = FakeActions([CardMenuSection(title: "Apps", items: [CardMenuItem(title: "Mail: 4%", actionTitle: "Quit Mail", action: .quit(mail))])])
        let actionMenu = CardActionMenu(actions: actions)
        let menu = open(.cpu, actionMenu)
        #expect(menu.items.map(\.title) == ["Reading", "", "Measuring apps…", "Settings"])
        actionMenu.open()
        try await wait { menu.items.map(\.title) == ["Reading", "", "Apps", "Mail: 4%", "Settings"] }
        let submenu = try #require(menu.items[3].submenu)
        #expect(submenu.items.map(\.title) == ["Quit Mail"])
        choose(submenu.items[0])
        try await wait { actions.performed == [.quit(mail)] }
    }

    @Test func `a menu that closes first is left alone, and another menu's closing changes nothing`() async throws {
        let actions = FakeActions([CardMenuSection(items: [CardMenuItem(title: "Mute Microphone", action: .setMuted(true, microphone: 1))])])
        let actionMenu = CardActionMenu(actions: actions)
        let closed = open(.audio, actionMenu)
        actionMenu.open()
        actionMenu.close(closed)
        let next = open(.audio, actionMenu)
        actionMenu.open()
        actionMenu.close(closed)
        try await wait { next.numberOfItems == 4 }
        #expect(closed.numberOfItems == 2)
    }

    @Test func `what takes a moment goes below without touching what is there`() async throws {
        let measured = CardMenuSection(title: "Disk activity", items: [CardMenuItem(line: "The disks are quiet")])
        let actions = FakeActions([CardMenuSection(items: [CardMenuItem(title: "Eject", action: .useOutput(1))])], measured: [measured])
        let actionMenu = CardActionMenu(actions: actions)
        let menu = open(.storage, actionMenu)
        actionMenu.open()
        try await wait { menu.items.map(\.title) == ["Reading", "", "Eject", "", "Measuring disk activity…", "Settings"] }
        let eject = menu.items[2]
        try await wait { menu.items.map(\.title) == ["Reading", "", "Eject", "", "Disk activity", "The disks are quiet", "Settings"] }
        #expect(menu.items[2] === eject)
    }

    @Test func `a line without an action can't be chosen`() async throws {
        let actionMenu = CardActionMenu(actions: FakeActions([CardMenuSection(items: [CardMenuItem(line: "Playing: Music")])]))
        let menu = open(.audio, actionMenu)
        actionMenu.open()
        try await wait { menu.numberOfItems == 4 }
        #expect(menu.items[2].title == "Playing: Music")
        #expect(!menu.items[2].isEnabled && menu.items[2].action == nil)
    }

    @Test func `an action that fails is announced`() async throws {
        var failures = 0
        let actions = FakeActions([CardMenuSection(items: [CardMenuItem(title: "Speakers", action: .useOutput(1))])], works: false)
        let actionMenu = CardActionMenu(actions: actions) { failures += 1 }
        let menu = open(.audio, actionMenu)
        actionMenu.open()
        try await wait { menu.numberOfItems == 4 }
        choose(menu.items[2])
        try await wait { failures == 1 }
    }
}

struct CardChoiceTests {
    @Test func `one output is no choice, and a microphone without a mute isn't offered one`() {
        let speakers = AudioControl.Output(id: 1, name: "Speakers", isCurrent: true)
        let headset = AudioControl.Output(id: 2, name: "Headset", isCurrent: false)
        #expect(AudioControl.sections(outputs: [speakers], microphone: nil).isEmpty)
        #expect(AudioControl.sections(outputs: [speakers, headset], microphone: .init(id: 3, isMuted: true)) == [
            CardMenuSection(title: "Play sound through", items: [
                CardMenuItem(title: "Speakers", isOn: true, action: .useOutput(1)),
                CardMenuItem(title: "Headset", action: .useOutput(2)),
            ]),
            CardMenuSection(items: [CardMenuItem(title: "Unmute Microphone", action: .setMuted(false, microphone: 3))]),
        ])
    }

    @Test func `what plays comes first, and only when an app is known`() {
        #expect(AudioControl.sections(outputs: [], microphone: nil, playing: ["Music", "Safari"]) == [CardMenuSection(items: [CardMenuItem(line: "Playing: Music, Safari")])])
        #expect(AudioControl.sections(outputs: [], microphone: nil, playing: []).isEmpty)
    }

    @Test func `processes are named after the app a person knows`() {
        let safari = RunningApp(pid: 1, name: "Safari", path: "/Applications/Safari.app")
        let preview = RunningApp(pid: 2, name: "Safari Technology Preview", path: "/Applications/Safari Technology Preview.app")
        let claude = RunningApp(pid: 3, name: "Claude", path: "/Applications/Claude.app")
        let helper = RunningApp(pid: 4, name: "Claude Helper", path: "/Applications/Claude.app/Contents/Frameworks/Claude Helper.app")
        let thaw = RunningApp(pid: 5, name: "Thaw", path: "/Applications/Thaw.app")
        let system = RunningApp(pid: 6, name: "Control Center", path: "/System/Library/CoreServices/ControlCenter.app")
        let apps = RunningApp.recognizable(inDock: [safari, preview, claude], others: [helper, thaw, system])
        #expect(apps == [safari, preview, claude, thaw])

        let webPage = "/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.GPU.xpc/Contents/MacOS/com.apple.WebKit.GPU"
        #expect(AppUse.names(of: [
            (4, "/Applications/Claude.app/Contents/Frameworks/Claude Helper.app/Contents/MacOS/Claude Helper", "Claude Helper"),
            (3, "/Applications/Claude.app/Contents/MacOS/Claude", "Claude"),
            (10, webPage, "Safari Technology Preview Graphics and Media"),
            (11, webPage, "Notes Graphics and Media"),
            (12, "/usr/bin/caffeinate", nil),
            (13, "/usr/libexec/tool", "Safari Tool"),
        ], among: apps) == ["Claude", "Safari Technology Preview"])
    }

    @Test func `only what holds off sleep now keeps the Mac awake`() {
        func assertion(_ type: String, level: Int = 255) -> [String: Any] {
            ["AssertType": type, "AssertLevel": level]
        }
        let pids = AwakeReader.pids([
            1: [assertion("BackgroundTask"), assertion("PreventUserIdleSystemSleep")], 2: [assertion("PreventUserIdleDisplaySleep")],
            3: [assertion("UserIsActive")], 4: [assertion("PreventUserIdleSystemSleep", level: 0)], 5: [assertion("NoDisplaySleepAssertion")],
        ])
        #expect(pids.sorted() == [1, 2, 5])
        #expect(AwakeReader.section(["Zoom"]) == CardMenuSection(title: "Keeping the Mac awake", items: [CardMenuItem(line: "Zoom")]))
        #expect(AwakeReader.section([]) == nil)
    }

    @Test func `the address is offered to copy`() {
        #expect(NetworkReader.section(address: "192.168.1.20")?.items == [CardMenuItem(title: "Copy 192.168.1.20", action: .copy("192.168.1.20"))])
        #expect(NetworkReader.section(address: nil) == nil)
        #expect(NetworkReader.addresses()["lo0"] == "127.0.0.1")
    }

    private func volume(_ path: String, _ disk: String, free: UInt64, pool: String) -> ExternalDisk.Volume {
        var volume = volume(path, disk)
        volume.space = .init(free: free, pool: pool)
        return volume
    }

    @Test func `free space is told once for what shares it`() {
        let disks = ExternalDisk.disks([
            volume("/", "disk0", external: false),
            volume("/Volumes/T7", "disk4", free: 120_000_000_000, pool: "disk5"),
            volume("/Volumes/Photos", "disk6", free: 80_100_000_000, pool: "disk7"), volume("/Volumes/Music", "disk6", free: 80_000_000_000, pool: "disk7"),
            volume("/Volumes/Windows", "disk6", free: 40_000_000_000, pool: "/dev/disk6s3"),
            volume("/Volumes/Silent", "disk8"),
        ])
        let and = { (names: [String]) in names.formatted(.list(type: .and)) }
        #expect(ExternalDisk.section(disks)?.items.map(\.title) == [
            "T7: 120 GB free", "Eject T7",
            "\(and(["Photos", "Music"])): 80 GB free, shared", "Windows: 40 GB free", "Eject \(and(["Photos", "Music", "Windows"]))",
            "Eject Silent",
        ])
    }

    @Test func `a disk stays the same while its free space changes, but not when its volumes do`() {
        let before = ExternalDisk(disk: "disk4", volumes: [volume("/Volumes/T7", "disk4", free: 100, pool: "disk5")])
        #expect(before.isAmong([ExternalDisk(disk: "disk4", volumes: [volume("/Volumes/T7", "disk4", free: 50, pool: "disk5")])]))
        #expect(!before.isAmong([ExternalDisk(disk: "disk4", volumes: [volume("/Volumes/Other", "disk4", free: 100, pool: "disk5")])]))
        #expect(!before.isAmong([ExternalDisk(disk: "disk6", volumes: [volume("/Volumes/T7", "disk6", free: 100, pool: "disk5")])]))
        #expect(!before.isAmong([]))
    }

    private func volume(_ path: String, _ disk: String, external: Bool = true, shown: Bool = true) -> ExternalDisk.Volume {
        ExternalDisk.Volume(path: path, name: String(path.split(separator: "/").last ?? "Macintosh HD"), disk: disk, isExternal: external, isShown: shown)
    }

    @Test func `only external disks are listed, each once with the volumes Finder shows`() {
        let disks = ExternalDisk.disks([
            volume("/", "disk0", external: false), volume("/Volumes/Old System", "disk0", external: false),
            volume("/Volumes/Photos", "disk4"), volume("/Volumes/Music", "disk4"), volume("/Volumes/EFI", "disk4", shown: false),
            volume("/Volumes/Image", "disk6", external: false), volume("/Volumes/Backup", "disk10"),
        ])
        #expect(disks.map(\.disk) == ["disk4", "disk10"])
        #expect(ExternalDisk.section(disks)?.items.map(\.title) == ["Eject \(["Photos", "Music"].formatted(.list(type: .and)))", "Eject Backup"])
        #expect(ExternalDisk.section([]) == nil)
    }

    @Test func `a Mac started from an external disk doesn't offer to eject it`() {
        #expect(ExternalDisk.disks([volume("/", "disk4"), volume("/Volumes/Data", "disk4")]).isEmpty)
        #expect(ExternalDisk.disks([volume("/Volumes/Data", "disk4")]).isEmpty, "without knowing the system's disk, none is safe")
    }

    @Test func `helpers count for the innermost app they are in`() {
        let xcode = RunningApp(pid: 1, name: "Xcode", path: "/Applications/Xcode.app")
        let simulator = RunningApp(pid: 2, name: "Simulator", path: "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app")
        let processes = [
            AppUse.Process(pid: 1, path: "/Applications/Xcode.app/Contents/MacOS/Xcode", memory: 10),
            AppUse.Process(pid: 2, path: "/elsewhere/Simulator", memory: 20),
            AppUse.Process(pid: 3, path: "/Applications/Xcode.app/Contents/Developer/Applications/Simulator.app/Contents/helper", memory: 30),
            AppUse.Process(pid: 4, path: "/Applications/Xcode.app/Contents/helper", memory: 40),
            AppUse.Process(pid: 5, path: "/Applications/Xcode.appendix/tool", memory: 50),
        ]
        #expect(AppUse.total(processes, of: [xcode, simulator]) { Double($0.memory) }.map(\.use) == [50, 50])
    }

    @Test func `processor use is a share of the whole Mac, the busiest first`() {
        let apps = (1 ... 7).map { RunningApp(pid: $0, name: "App \($0)", path: nil) }
        let before = (1 ... 6).map { AppUse.Process(pid: $0, path: "", processorTime: .seconds(100)) }
        let after = (1 ... 7).map { AppUse.Process(pid: $0, path: "", processorTime: .seconds(100) + .milliseconds(Int($0) * 100)) }
        let section = AppUse.processorSection(before, after, available: .seconds(10), apps: apps)
        // The seventh couldn't be read before and has used more than fits in between, so its share is unknown.
        #expect(section?.items.map(\.title) == ["App 6", "App 5", "App 4", "App 3", "App 2"].enumerated().map { "\($1): \((0.06 - Double($0) / 100).formatted(.percent.precision(.fractionLength(0))))" })
        #expect(section?.items.first?.actionTitle == "Quit App 6")
    }

    @Test func `an app that opened during the measure counts with all it used`() {
        let apps = (1 ... 2).map { RunningApp(pid: $0, name: "App \($0)", path: nil) }
        let before = [AppUse.Process(pid: 1, path: "", processorTime: .seconds(100))]
        let after = [AppUse.Process(pid: 1, path: "", processorTime: .seconds(101)), AppUse.Process(pid: 2, path: "", processorTime: .seconds(5))]
        let section = AppUse.processorSection(before, after, available: .seconds(10), apps: apps)
        #expect(section?.items.map(\.actionTitle) == ["Quit App 2", "Quit App 1"])
        let shares = [0.5, 0.1].map { $0.formatted(.percent.precision(.fractionLength(0))) }
        #expect(section?.items.map(\.title) == ["App 2: \(shares[0])", "App 1: \(shares[1])"])
    }

    @Test func `an idle app isn't offered to quit`() {
        let apps = (1 ... 3).map { RunningApp(pid: $0, name: "App \($0)", path: nil) }
        let before = (1 ... 3).map { AppUse.Process(pid: $0, path: "", processorTime: .seconds(100)) }
        var after = before
        after[1].processorTime += .seconds(1)
        #expect(AppUse.processorSection(before, after, available: .seconds(10), apps: apps)?.items.map(\.actionTitle) == ["Quit App 2"])
        #expect(AppUse.processorSection(before, before, available: .seconds(10), apps: apps) == nil)
    }

    @Test func `a process's time and memory are what the system says of it`() throws {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let expected = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
        let own = try #require(AppUse.processes().first { $0.pid == getpid() })
        #expect(abs(own.processorTime / .seconds(1) - expected) < 1)
        #expect(own.processorTime / .seconds(1) > expected * 0.5)
        #expect(own.memory > 1_000_000)
    }

    @Test func `this Mac's own disk is never offered`() {
        #expect(ExternalDisk.volumes().contains { $0.path == "/" }, "the check against the system's disk needs it")
        #expect(!ExternalDisk.mounted().contains { $0.volumes.contains { $0.path == "/" || $0.path.hasPrefix("/System") } })
    }
}

struct SoundOutputTests {
    @Test func `a listener gets the last value at once, then each that differs`() async {
        let broadcast = Broadcast<SoundOutput?>()
        let speakers = SoundOutput(name: "Speakers", volume: 0.4, isMuted: false)
        broadcast.send(speakers)
        var values = broadcast.stream().makeAsyncIterator()
        #expect(await values.next() == .some(speakers))
        broadcast.send(speakers)
        broadcast.send(nil)
        #expect(await values.next() == .some(nil))
    }

    @Test func `a listener that stops is forgotten`() async throws {
        let broadcast = Broadcast<Int>()
        let listener = Task {
            for await _ in broadcast.stream() {}
        }
        try await wait { broadcast.listenerCount == 1 }
        listener.cancel()
        try await wait { broadcast.listenerCount == 0 }
    }

    @Test func `the sound output carries what the card shows`() {
        let monitor = AudioDevice(id: 1, name: "MSI", connection: "HDMI", isVirtual: false, kilohertz: 48)
        #expect(AudioSnapshot(output: monitor, volume: nil, isMuted: true).soundOutput == SoundOutput(name: "MSI", volume: nil, isMuted: true))
        #expect(AudioSnapshot().soundOutput == nil)
    }
}
