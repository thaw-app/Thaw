//
//  AwakeReader.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import IOKit.pwr_mgt

/// The apps that asked the Mac not to sleep.
enum AwakeReader {
    private static let sleepTypes: Set<String> = [
        kIOPMAssertPreventUserIdleSystemSleep, kIOPMAssertPreventUserIdleDisplaySleep, kIOPMAssertionTypePreventSystemSleep,
        kIOPMAssertionTypeNoIdleSleep, kIOPMAssertionTypeNoDisplaySleep,
    ]

    static func section() -> CardMenuSection? {
        var copy: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&copy) == kIOReturnSuccess,
              let assertions = copy?.takeRetainedValue() as? [NSNumber: [[String: Any]]]
        else { return nil }
        return section(AppUse.names(of: pids(assertions)))
    }

    static func section(_ apps: [String]) -> CardMenuSection? {
        apps.isEmpty ? nil : CardMenuSection(title: "Keeping the Mac awake", items: apps.map(CardMenuItem.init(line:)))
    }

    /// Those that hold off sleep now, as an assertion can also be about something else or be switched off.
    static func pids(_ assertions: [NSNumber: [[String: Any]]]) -> [pid_t] {
        assertions.filter { _, held in
            held.contains { assertion in
                (assertion[kIOPMAssertionTypeKey] as? String).map(sleepTypes.contains) == true && assertion[kIOPMAssertionLevelKey] as? Int != Int(kIOPMAssertionLevelOff)
            }
        }
        .map(\.key.int32Value)
    }
}
