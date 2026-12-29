//
//  SoundItemScrollTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw

private func wheel(_ deltaY: CGFloat, at timestamp: TimeInterval, inverted: Bool = false) -> ScrollSample {
    ScrollSample(deltaY: deltaY, isPrecise: false, isInverted: inverted, phase: .none, timestamp: timestamp)
}

private func trackpad(_ deltaY: CGFloat, _ phase: ScrollSample.Phase = .moving, x deltaX: CGFloat = 0, at timestamp: TimeInterval, inverted: Bool = false) -> ScrollSample {
    ScrollSample(deltaX: deltaX, deltaY: deltaY, isPrecise: true, isInverted: inverted, phase: phase, timestamp: timestamp)
}

@Suite("Scrolls on the Sound item as volume steps")
struct SoundItemScrollTests {
    @Test("Each wheel notch is one step, however far acceleration stretches it", arguments: [
        (CGFloat(1), 1), (0.1, 1), (12, 1), (-1, -1), (-12, -1), (0, 0),
    ])
    func wheelNotch(delta: CGFloat, steps: Int) {
        var scroll = SoundItemScroll()
        #expect(scroll.steps(for: wheel(delta, at: 1), isOverSoundItem: { true }) == steps)
    }

    @Test("Moving up is louder with natural scrolling on or off")
    func direction() {
        var scroll = SoundItemScroll()
        #expect(scroll.steps(for: wheel(1, at: 1), isOverSoundItem: { true }) == 1)
        #expect(scroll.steps(for: wheel(-1, at: 1.1, inverted: true), isOverSoundItem: { true }) == 1)
        #expect(scroll.steps(for: wheel(1, at: 1.2, inverted: true), isOverSoundItem: { true }) == -1)
    }

    @Test("Trackpad travel adds up to steps, and turning back starts from zero")
    func trackpadTravel() {
        var scroll = SoundItemScroll()
        #expect(scroll.steps(for: trackpad(0, .began, at: 1), isOverSoundItem: { true }) == 0)
        #expect(scroll.steps(for: trackpad(15, at: 1.01), isOverSoundItem: { true }) == 0)
        #expect(scroll.steps(for: trackpad(15, at: 1.02), isOverSoundItem: { true }) == 1)
        #expect(scroll.steps(for: trackpad(-15, at: 1.03), isOverSoundItem: { true }) == 0)
        #expect(scroll.steps(for: trackpad(-50, at: 1.04), isOverSoundItem: { true }) == -3)
    }

    @Test("Momentum, sideways swipes and a repeat of one event change nothing but stay the item's")
    func ignored() {
        var scroll = SoundItemScroll()
        _ = scroll.steps(for: trackpad(0, .began, at: 1), isOverSoundItem: { true })
        #expect(scroll.steps(for: trackpad(10, x: 60, at: 1.01), isOverSoundItem: { true }) == 0)
        #expect(scroll.steps(for: trackpad(40, at: 1.02), isOverSoundItem: { true }) == 2)
        #expect(scroll.steps(for: trackpad(40, at: 1.02), isOverSoundItem: { true }) == 0)
        #expect(scroll.steps(for: trackpad(80, .momentum, at: 2), isOverSoundItem: { false }) == 0)
    }

    @Test("A gesture that started elsewhere stays the show and hide gesture when Sound slides under it")
    func startedElsewhere() {
        var scroll = SoundItemScroll()
        #expect(scroll.steps(for: trackpad(0, .began, at: 1), isOverSoundItem: { false }) == nil)
        #expect(scroll.steps(for: trackpad(40, at: 1.01), isOverSoundItem: { true }) == nil)
        #expect(scroll.steps(for: trackpad(40, at: 3), isOverSoundItem: { true }) == nil, "resting the fingers doesn't start a new gesture")
        #expect(scroll.steps(for: trackpad(40, .momentum, at: 3.1), isOverSoundItem: { true }) == nil)
        #expect(scroll.steps(for: trackpad(0, .began, at: 4), isOverSoundItem: { true }) == 0)
    }

    @Test("A gesture that started on Sound never becomes the show and hide gesture")
    func startedOnSound() {
        var scroll = SoundItemScroll()
        #expect(scroll.steps(for: wheel(1, at: 1), isOverSoundItem: { true }) == 1)
        #expect(scroll.steps(for: wheel(1, at: 1.2), isOverSoundItem: { false }) == 1)
        #expect(scroll.steps(for: wheel(1, at: 1.2 + SoundItemScroll.wheelPause * 2), isOverSoundItem: { false }) == nil)
    }

    @Test("A gesture that lasts through turning the setting off and on isn't the item's", arguments: [true, false])
    func settingTurnedOffMidGesture(startsOnSound: Bool) {
        var scroll = SoundItemScroll()
        _ = scroll.steps(for: trackpad(0, .began, at: 1), isOverSoundItem: { startsOnSound })
        #expect(scroll.steps(for: trackpad(40, at: 1.01), isEnabled: false, isOverSoundItem: { true }) == nil)
        #expect(scroll.steps(for: trackpad(40, at: 1.02), isOverSoundItem: { true }) == nil)
        #expect(scroll.steps(for: trackpad(0, .began, at: 2), isOverSoundItem: { true }) == 0)
        #expect(scroll.steps(for: trackpad(40, at: 2.01), isOverSoundItem: { true }) == 2)
    }

    @Test("Wheel events read as notches without a phase")
    func readsWheelEvent() throws {
        let cgEvent = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: 2, wheel2: 0, wheel3: 0))
        let sample = try ScrollSample(#require(NSEvent(cgEvent: cgEvent)))
        #expect(!sample.isPrecise)
        #expect(sample.phase == .none)
        #expect(sample.deltaY > 0)
    }

    @Test("Trackpad events read their phases", arguments: [
        (CGEventField.scrollWheelEventScrollPhase, Int64(1), ScrollSample.Phase.began),
        (.scrollWheelEventScrollPhase, 128, .began),
        (.scrollWheelEventScrollPhase, 2, .moving),
        (.scrollWheelEventMomentumPhase, 2, .momentum),
    ])
    func readsPhase(field: CGEventField, value: Int64, phase: ScrollSample.Phase) throws {
        let cgEvent = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: 8, wheel2: 0, wheel3: 0))
        cgEvent.setIntegerValueField(field, value: value)
        let sample = try ScrollSample(#require(NSEvent(cgEvent: cgEvent)))
        #expect(sample.isPrecise)
        #expect(sample.phase == phase)
    }

    @MainActor
    @Test("Apple's Sound item and Thaw's are the Sound item, and nothing else is")
    func soundItems() {
        #expect(MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.sound").isSoundItem)
        #expect(MenuBarItemTag(namespace: .string(SystemExtraStandIn.sound.bundleIdentifier), title: "Item-0").isSoundItem)
        #expect(!MenuBarItemTag(namespace: .menuBarAgent, title: "com.apple.menuextra.wifi").isSoundItem)
        #expect(!MenuBarItemTag(namespace: .string("com.example.sound"), title: "Sound").isSoundItem)
        #expect(!MenuBarItemTag(namespace: .string(SystemExtraStandIn.wiFi.bundleIdentifier), title: "Item-0").isSoundItem)
    }
}
