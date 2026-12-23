//
//  ThawBarReasonTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import os
import Testing
@testable import Thaw

@Suite("Why the Thaw Bar opens")
struct ThawBarReasonTests {
    @Test("The setting wins, then macOS's overflow, then the notch, and the measured check comes last", arguments: [
        (true, true, true, true, ThawBarReason?.some(.setting)),
        (false, true, true, true, .systemOverflow),
        (false, false, true, true, .notchOverflow),
        (false, false, false, true, .itemsDontFit),
        (false, false, false, false, nil),
    ])
    func order(setting: Bool, systemOverflow: Bool, notch: Bool, overflowsInline: Bool, expected: ThawBarReason?) {
        let reason = ThawBarReason.resolve(
            settingIsOn: setting,
            isSystemOverflowActive: systemOverflow,
            notchPushedItemsOut: notch,
            itemsOverflowInline: { overflowsInline }
        )
        #expect(reason == expected)
    }

    @Test("The bar is measured only when nothing before it decides")
    func measuresLast() {
        var measured = 0
        let measure = {
            measured += 1
            return true
        }
        _ = ThawBarReason.resolve(settingIsOn: true, isSystemOverflowActive: false, notchPushedItemsOut: false, itemsOverflowInline: measure)
        _ = ThawBarReason.resolve(settingIsOn: false, isSystemOverflowActive: true, notchPushedItemsOut: false, itemsOverflowInline: measure)
        _ = ThawBarReason.resolve(settingIsOn: false, isSystemOverflowActive: false, notchPushedItemsOut: true, itemsOverflowInline: measure)
        #expect(measured == 0)
        #expect(ThawBarReason.resolve(settingIsOn: false, isSystemOverflowActive: false, notchPushedItemsOut: false) == nil,
                "callers that don't measure never get the measured reason")
    }

    @Test("VoiceOver hears why the bar opened on its own, in one sentence it can join to an item's name")
    func voiceOverNotes() {
        #expect(ThawBarReason.setting.voiceOverNote == nil)
        let notes = ThawBarReason.allCases.filter(\.isFallback).compactMap(\.voiceOverNote)
        #expect(notes.count == 3)
        #expect(Set(notes).count == 3)
        #expect(notes.allSatisfy { !$0.hasSuffix(".") })
    }
}

@MainActor
@Suite("Each display's last Thaw Bar fallback")
struct ThawBarFallbacksTests {
    private let morning = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test("A display's newer fallback replaces its older one and leaves the other displays' alone")
    func recordReplaces() {
        let fallbacks = ThawBarFallbacks()
        fallbacks.record(.notchOverflow, on: 2, at: morning)
        fallbacks.record(.itemsDontFit, on: 1, at: morning)
        fallbacks.record(.systemOverflow, on: 2, at: morning + 60)

        #expect(fallbacks.all.map(\.displayID) == [1, 2], "one record a display, in display order")
        #expect(fallbacks.last(on: 2) == ThawBarFallback(displayID: 2, reason: .systemOverflow, date: morning + 60))
        #expect(fallbacks.last(on: 1)?.reason == .itemsDontFit)
        #expect(fallbacks.last(on: 3) == nil)
        #expect(fallbacks.last(on: nil) == nil, "a display that isn't connected has none")
    }

    @Test("An open the setting asked for isn't a fallback, and leaves the last one in place")
    func settingIsNotRecorded() {
        let fallbacks = ThawBarFallbacks()
        fallbacks.record(.setting, on: 1, at: morning)
        #expect(fallbacks.all.isEmpty)
        fallbacks.record(.itemsDontFit, on: 1, at: morning)
        fallbacks.record(.setting, on: 1, at: morning + 60)
        #expect(fallbacks.last(on: 1)?.date == morning)
    }

    @Test("Mirroring the same records again doesn't notify observers")
    func sameMirrorIsNoChange() {
        let fallbacks = ThawBarFallbacks()
        let records = [
            ThawBarFallback(displayID: 2, reason: .notchOverflow, date: morning),
            ThawBarFallback(displayID: 1, reason: .itemsDontFit, date: morning),
        ]
        fallbacks.mirror(records)
        #expect(fallbacks.all.map(\.displayID) == [1, 2])

        let changed = OSAllocatedUnfairLock(initialState: false)
        withObservationTracking {
            _ = fallbacks.all
        } onChange: {
            changed.withLock { $0 = true }
        }
        fallbacks.mirror(records.reversed())
        #expect(!changed.withLock { $0 })
        fallbacks.mirror([])
        #expect(changed.withLock { $0 })
        #expect(fallbacks.all.isEmpty)
    }
}
