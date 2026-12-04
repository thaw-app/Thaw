//
//  PunktoSingleInstanceTests.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import MenuBarModel
@testable import PunktoApp
import Testing

struct PunktoSingleInstanceTests {
    private typealias Process = SingleInstanceRule.RunningProcess

    private static let release = "org.thaw.punkto"
    private static let debug = "org.thaw.punkto.debug"

    private func decision(running: [Process], arguments: [pid_t: [String]] = [:]) -> SingleInstanceRule.Decision {
        SingleInstanceRule.decide(
            ownProcessIdentifier: 10,
            isAppLaunch: true,
            lock: .acquired,
            relaunchedFrom: nil,
            running: PunktoSingleInstance.appLaunches(among: running, ownBundleIdentifier: Self.debug) { arguments[$0] },
            isCopy: { PunktoSingleInstance.isCopy(bundleIdentifier: $0, ownBundleIdentifier: Self.debug) }
        )
    }

    @Test("a release copy stops a debug copy from starting next to it, and other apps don't")
    func anotherBuildIsACopy() {
        let punkto = Process(processIdentifier: 20, parentProcessIdentifier: 1, bundleIdentifier: Self.release, localizedName: "Punkto")
        let thaw = Process(processIdentifier: 30, parentProcessIdentifier: 1, bundleIdentifier: "com.stonerl.Thaw")

        #expect(decision(running: [punkto, thaw], arguments: [20: ["Punkto"]]) == .ask(others: [punkto], lockHeldElsewhere: false))
        #expect(decision(running: [thaw]) == .proceed)
    }

    @Test("an About window or panel left running is not a copy", arguments: PunktoSingleInstance.sideProcessArguments)
    func sideProcessesAreNotCopies(argument: String) {
        // About outlives the panel that started it, so nothing but its arguments tells it apart.
        let orphan = Process(processIdentifier: 20, parentProcessIdentifier: 1, bundleIdentifier: Self.release, localizedName: "Punkto")

        #expect(decision(running: [orphan], arguments: [20: ["Punkto", argument]]) == .proceed)
    }

    @Test("a process's launch arguments, which tell a panel from a copy, are read from the kernel")
    func readsLaunchArguments() {
        #expect(ProcessTable.arguments(for: getpid()) == ProcessInfo.processInfo.arguments)
        #expect(ProcessTable.arguments(for: pid_t.max) == nil)
    }

    @Test("the prompt names the copy that is running")
    func promptNamesTheOtherCopy() {
        let prompt = PunktoSingleInstancePrompt(.one("Punkto"), appName: "Punkto Debug")

        #expect(prompt.title == "Punkto Is Already Running")
        #expect(prompt.continueButton == "Quit Punkto and Continue")
        #expect(prompt.failureMessage == "Punkto didn't quit, so this copy of Punkto Debug will quit instead.")
    }
}
