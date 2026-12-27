//
//  CaptureGateTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import os.lock
import Testing
@testable import Thaw

@Suite("When a screenshot may run")
struct CaptureGateTests {
    /// Shows each scene once, then the last one for good.
    private static func scenes(_ scenes: CaptureGate.Scene...) -> @Sendable () -> CaptureGate.Scene {
        let left = OSAllocatedUnfairLock(initialState: scenes)
        return { left.withLock { $0.count > 1 ? $0.removeFirst() : $0[0] } }
    }

    @Test("A desktop is captured and a full-screen app is not")
    func settledScenes() async {
        #expect(await CaptureGate.settles(scene: Self.scenes(.desktop)))
        #expect(await !CaptureGate.settles(scene: Self.scenes(.fullscreen)))
    }

    @Test("A Space change is waited out, and what it ends on decides")
    func changingScenes() async {
        #expect(await CaptureGate.settles(every: .milliseconds(1), scene: Self.scenes(.changing, .changing, .desktop)))
        #expect(await !CaptureGate.settles(every: .milliseconds(1), scene: Self.scenes(.changing, .changing, .fullscreen)))
    }

    @Test("A display that never settles is captured in the end")
    func endlessChange() async {
        #expect(await CaptureGate.settles(every: .milliseconds(1), scene: Self.scenes(.changing)))
    }

    @Test("Bounds across two displays belong to the one showing most of them", arguments: [(-10, 2), (-90, 1)])
    func spanningBounds(x: Int, display: CGDirectDisplayID) {
        let displays: [(id: CGDirectDisplayID, bounds: CGRect)] = [
            (1, CGRect(x: -1000, y: 0, width: 1000, height: 800)),
            (2, CGRect(x: 0, y: 0, width: 1000, height: 800)),
        ]
        #expect(ScreenCapture.display(showingMostOf: CGRect(x: x, y: 0, width: 100, height: 24), among: displays) == display)
    }

    @Test("An answer passes through")
    func answers() async {
        let gate = CaptureGate()
        #expect(await gate.run { 7 } == 7)
        #expect(!gate.isPaused)
    }

    @Test("A screenshot that hangs is given up, and the next one is held back")
    func hangPauses() async {
        let gate = CaptureGate()
        let hung = await gate.run(within: .milliseconds(20)) { () -> Int? in
            await withUnsafeContinuation { (_: UnsafeContinuation<Int?, Never>) in }
        }
        #expect(hung == nil)
        #expect(gate.isPaused)
        #expect(await gate.run { 7 } == nil)
    }

    @Test("Pauses double while hangs return and start short again after some quiet")
    func pauseLengths() {
        var pause = EscalatingPause(initial: .seconds(120), maximum: .seconds(480), resetAfter: .seconds(300))
        var now = ContinuousClock.now
        var lengths = [Duration]()
        for _ in 0 ..< 4 {
            let length = pause.start(at: now)
            lengths.append(length)
            now += length + .seconds(10)
        }
        #expect(lengths == [.seconds(120), .seconds(240), .seconds(480), .seconds(480)])
        let afterQuiet = pause.start(at: now + .seconds(301))
        #expect(afterQuiet == .seconds(120))
    }
}
