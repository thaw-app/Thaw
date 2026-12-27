//
//  main.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Darwin
import Foundation
import Thwidgets

/// What the cards cost: each reading by itself, then this process while the cards are shown, hidden one by one, and out of sight.
@MainActor
func bench() async {
    let reader = SystemReader()
    await reader.restart()
    for card in Card.allCases {
        let start = ContinuousClock.now
        for _ in 0 ..< 200 {
            _ = await reader.samples(for: [card])
        }
        let micros = (ContinuousClock.now - start) / .microseconds(200)
        print("\(card.title): \(micros.formatted(.number.precision(.fractionLength(1)))) µs a reading")
    }

    let file = FileManager.default.temporaryDirectory.appending(path: "CardBench-\(getpid()).json")
    defer { try? FileManager.default.removeItem(at: file) }
    let store = CardSettingsStore(file: file)
    for card in Card.allCases {
        _ = try? store.place(card, .both)
    }
    let engine = CardEngine(surface: .window, store: store)
    engine.isMounted = true
    for (name, isPresented, quiet, seconds) in [("Shown", true, [], 15), ("Hidden in the menu bar", true, Card.allCases, 120), ("Off screen", false, [], 15)] {
        engine.quiet = Set(quiet)
        engine.isPresented = isPresented
        try? await Task.sleep(for: .seconds(1))
        let before = usage()
        try? await Task.sleep(for: .seconds(seconds))
        let after = usage()
        let share = (after.seconds - before.seconds) / Double(seconds) * 100
        print("\(name): \(share.formatted(.number.precision(.fractionLength(4))))% of a core, \(after.wakes - before.wakes) context switches in \(seconds) s")
    }
}

func usage() -> (seconds: Double, wakes: Int) {
    var info = rusage()
    getrusage(RUSAGE_SELF, &info)
    let micros = Double(info.ru_utime.tv_usec + info.ru_stime.tv_usec)
    return (Double(info.ru_utime.tv_sec + info.ru_stime.tv_sec) + micros / 1_000_000, info.ru_nvcsw + info.ru_nivcsw)
}

await bench()
