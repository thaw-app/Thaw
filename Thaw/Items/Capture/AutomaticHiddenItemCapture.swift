//
//  AutomaticHiddenItemCapture.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Combine
import Foundation
import MenuBarModel

/// Takes the pictures hidden items are missing while nobody is using the Mac, when the person turned
/// that on. Each item gets one automatic try per launch; Capture Hidden Items stays the way to retry.
@MainActor
final class AutomaticHiddenItemCapture {
    /// The app as the capture reads it, so a test can script it without a menu bar.
    struct Environment {
        var isEnabled: @MainActor () -> Bool
        var usesAppIcons: @MainActor () -> Bool
        var mayReveal: @MainActor () -> Bool
        /// The hidden items a capture would give their first picture, by tag identifier.
        var itemsNeedingPictures: @MainActor () -> Set<String>
        var displaysAwake: @MainActor () -> Bool
        var isCaptureRunning: @MainActor () -> Bool
        var isScreenLocked: @MainActor () -> Bool
        var isPanelOpen: @MainActor () -> Bool
        var isZenModeActive: @MainActor () -> Bool
        var isMenuBarHidden: @MainActor () -> Bool
        var isMenuBarFull: @MainActor () -> Bool
        /// Seconds since the keyboard or pointer was last touched.
        var secondsSinceInput: @MainActor () -> TimeInterval
        /// Asked last, right before a pass: each costs more than the rest together.
        var isMenuOpen: @MainActor () async -> Bool
        var isScreenShared: @MainActor () -> Bool
        /// Reads the pictures saved by an earlier run, which a launch leaves on disk until something draws them.
        /// Without them every hidden item would look as if it had none.
        var loadSavedPictures: @MainActor () async -> Void
        /// Reveals and photographs the items named, by tag identifier. Cancelling it conceals them again.
        var capture: @MainActor (Set<String>) async -> Void
        /// Lets the pictures loaded for the pass go again once nothing draws them.
        var releasePictures: @MainActor () -> Void
        var now: @MainActor () -> ContinuousClock.Instant = { ContinuousClock.now }
        /// Calls the closure again and again while the displays are awake, until the token is released.
        var repeating: @MainActor (@escaping @MainActor () async -> Void) -> AnyCancellable
        /// How often a running pass looks for input.
        var inputPollInterval = Duration.milliseconds(250)
    }

    private static let diagLog = DiagLog(category: "AutomaticHiddenItemCapture")

    private let environment: Environment
    /// The items a pass was already spent on, so one that can't be photographed isn't shown again and again.
    private var tried = Set<String>()
    /// Whether an item lacked a picture and a try at the last look. Kept between looks, because
    /// looking touches every hidden picture and the timer asks every few seconds.
    private var hasUntriedItems = false
    private var earliestPass: ContinuousClock.Instant
    private var timer: AnyCancellable?
    private var isPassRunning = false
    /// The last hold logged, so a tick that changes nothing logs nothing.
    private var loggedHold: AutomaticCaptureRules.Hold?

    var isWaitingForQuiet: Bool {
        timer != nil
    }

    init(environment: Environment) {
        self.environment = environment
        earliestPass = environment.now() + AutomaticCaptureRules.startDelay
    }

    /// Call when the setting or the hidden items change. Looks for items without a picture and
    /// keeps the timer only while there is something to wait for.
    func noteChange() {
        guard !isPassRunning else { return }
        let looksForItems = environment.isEnabled() && !environment.usesAppIcons() && environment.mayReveal()
        hasUntriedItems = looksForItems && !untriedItems().isEmpty
        let hold = AutomaticCaptureRules.hold(for: conditions())
        if let hold, !hold.liftsWithTime {
            log(hold)
            timer = nil
        } else if timer == nil {
            timer = environment.repeating { [weak self] in await self?.tick() }
        }
    }

    /// Lets every item be tried again, as when the person turns the setting on.
    func forgetTries() {
        tried.removeAll()
    }

    /// Starts a pass when nothing holds it. The timer calls this.
    func tick() async {
        guard !isPassRunning else { return }
        if let hold = AutomaticCaptureRules.hold(for: conditions()) {
            log(hold)
            if !hold.liftsWithTime {
                timer = nil
            }
            return
        }
        // Claimed before the first await, so a second tick can't start another pass meanwhile.
        isPassRunning = true
        let didRun = await runPassUnlessBusy()
        isPassRunning = false
        if didRun {
            noteChange()
        }
    }

    private func untriedItems() -> Set<String> {
        environment.itemsNeedingPictures().subtracting(tried)
    }

    private func conditions() -> AutomaticCaptureRules.Conditions {
        AutomaticCaptureRules.Conditions(
            isEnabled: environment.isEnabled(),
            usesAppIcons: environment.usesAppIcons(),
            mayReveal: environment.mayReveal(),
            hasUntriedItems: hasUntriedItems,
            displaysAwake: environment.displaysAwake(),
            isCaptureRunning: environment.isCaptureRunning(),
            isScreenLocked: environment.isScreenLocked(),
            isPanelOpen: environment.isPanelOpen(),
            isZenModeActive: environment.isZenModeActive(),
            isMenuBarHidden: environment.isMenuBarHidden(),
            isMenuBarFull: environment.isMenuBarFull(),
            untilEarliestPass: earliestPass - environment.now(),
            secondsSinceInput: environment.secondsSinceInput()
        )
    }

    /// The looks that cost the most, then the pass. False when one of them held it.
    private func runPassUnlessBusy() async -> Bool {
        if await environment.isMenuOpen() {
            log(.menuOpen)
            return false
        }
        if environment.isScreenShared() {
            log(.screenShared)
            return false
        }
        await environment.loadSavedPictures()
        defer { environment.releasePictures() }
        // Asked again: the looks above take a while, and someone may have come back or begun sharing meanwhile.
        if let hold = AutomaticCaptureRules.hold(for: conditions()) ?? (environment.isScreenShared() ? .screenShared : nil) {
            log(hold)
            return false
        }
        // Looked up again: with the saved pictures in, or one taken since, there may be nothing left to do.
        let wanted = untriedItems()
        guard !wanted.isEmpty else { return true }
        await runPass(for: wanted)
        return true
    }

    private func runPass(for wanted: Set<String>) async {
        let started = environment.now()
        loggedHold = nil
        Self.diagLog.info("Starting an automatic capture for \(wanted.count) hidden item(s) without a picture")

        let pass = Task { await environment.capture(wanted) }
        let watcher = Task { [environment] in
            // The sleep is cancelled once the pass is over, and input from then on interrupts nothing.
            while (try? await Task.sleep(for: environment.inputPollInterval)) != nil {
                let sinceStart = environment.now() - started
                if AutomaticCaptureRules.inputInterrupts(
                    secondsSinceInput: environment.secondsSinceInput(),
                    secondsSinceStart: sinceStart / .seconds(1)
                ) {
                    pass.cancel()
                    return true
                }
            }
            return false
        }
        // The timer cancels its tick when the displays sleep, and the pass ends with it.
        await withTaskCancellationHandler {
            await pass.value
        } onCancel: {
            pass.cancel()
        }
        watcher.cancel()
        let wasInterrupted = await watcher.value

        earliestPass = environment.now() + AutomaticCaptureRules.spacing
        // A pass that input, sleep or a lock cut short tried nothing for certain, so its items stay due.
        guard !wasInterrupted, !Task.isCancelled, !environment.isScreenLocked() else {
            Self.diagLog.info("The automatic capture stopped early (input: \(wasInterrupted)); its items stay due")
            return
        }
        tried.formUnion(wanted)
        let missing = environment.itemsNeedingPictures().intersection(wanted).count
        Self.diagLog.info("The automatic capture finished: \(wanted.count - missing) of \(wanted.count) item(s) have a picture now")
    }

    private func log(_ hold: AutomaticCaptureRules.Hold) {
        guard hold != loggedHold else { return }
        loggedHold = hold
        Self.diagLog.debug("No automatic capture now: \(String(describing: hold))")
    }
}
