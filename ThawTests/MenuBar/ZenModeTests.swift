//
//  ZenModeTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

@MainActor
@Suite("Automatic Zen Mode requests")
struct AutomaticZenRequestsTests {
    /// Applies each change as MenuBarManager does.
    @MainActor
    private struct Harness {
        let requests = AutomaticZenRequests()
        var isZenModeActive = false

        var cause: ZenModeCause? {
            requests.cause
        }

        /// A source asking with the cause it usually sees, or no longer asking.
        @discardableResult
        mutating func report(_ isActive: Bool, _ reason: AutomaticZenRequests.Reason) -> AutomaticZenRequests.Change {
            report(isActive ? (reason == .screenSharing ? .screenShared : .camera) : nil, from: reason)
        }

        @discardableResult
        mutating func report(_ cause: ZenModeCause?, from reason: AutomaticZenRequests.Reason) -> AutomaticZenRequests.Change {
            let change = requests.set(cause, from: reason, isZenModeActive: isZenModeActive)
            switch change {
            case .engage: isZenModeActive = true
            case .withdraw: isZenModeActive = false
            case .none: break
            }
            return change
        }

        mutating func toggleByHand() {
            requests.takeManualOwnership(turningOn: !isZenModeActive)
            isZenModeActive.toggle()
        }
    }

    @Test("A source that keeps asking after a manual off is ignored until it stops")
    func declinedSourceWaitsForItsEnd() {
        var zen = Harness()
        #expect(zen.report(true, .screenSharing) == .engage)
        zen.toggleByHand()

        #expect(zen.report(true, .screenSharing) == .none)
        #expect(!zen.isZenModeActive)
        #expect(zen.cause == nil)

        #expect(zen.report(false, .screenSharing) == .none)
        #expect(zen.report(true, .screenSharing) == .engage)
        #expect(zen.cause == .screenShared)
    }

    @Test("Another source still engages and withdraws after a manual off")
    func otherSourceStillEngages() {
        var zen = Harness()
        #expect(zen.report(true, .screenSharing) == .engage)
        zen.toggleByHand()

        #expect(zen.report(true, .recording) == .engage)
        #expect(zen.report(true, .screenSharing) == .none)
        #expect(zen.report(false, .recording) == .withdraw)
        #expect(!zen.isZenModeActive)
    }

    @Test("Zen Mode turned on by hand outlasts a source that ends")
    func manualOnOutlastsSource() {
        var zen = Harness()
        zen.toggleByHand()

        #expect(zen.report(true, .recording) == .none)
        #expect(zen.cause == .turnedOnByYou)
        #expect(zen.report(false, .recording) == .none)
        #expect(zen.isZenModeActive)
        zen.toggleByHand()
        #expect(zen.cause == nil)
    }

    @Test("A manual toggle declines every source asking at that moment")
    func manualToggleDeclinesAllAskingSources() {
        var zen = Harness()
        #expect(zen.report(true, .screenSharing) == .engage)
        #expect(zen.report(true, .recording) == .none)
        zen.toggleByHand()

        #expect(zen.report(true, .screenSharing) == .none)
        #expect(zen.report(true, .recording) == .none)
        #expect(!zen.isZenModeActive)
    }

    @Test("The cause follows what the source that turned Zen Mode on sees, until it stops asking")
    func causeFollowsItsSource() {
        var zen = Harness()
        zen.report(.screenMirrored, from: .screenSharing)
        #expect(zen.cause == .screenMirrored)
        zen.report(.screenShared, from: .screenSharing)
        #expect(zen.cause == .screenShared)
        zen.report(nil, from: .screenSharing)
        #expect(zen.cause == nil)
    }

    @Test("A shared screen outranks a call as the cause, and the call takes over when sharing ends")
    func sharedScreenComesFirst() {
        var zen = Harness()
        zen.report(.microphone, from: .recording)
        zen.report(.screenShared, from: .screenSharing)
        #expect(zen.cause == .screenShared)
        zen.report(nil, from: .screenSharing)
        #expect(zen.cause == .microphone)
    }

    @Test("A reading of the camera and microphone names what is in use")
    func recordingCause() {
        let caller = MicrophoneUser(processIdentifier: 1, bundleIdentifier: nil, name: "Call")
        #expect(ZenModeCause.recording(RecordingActivity()) == nil)
        #expect(ZenModeCause.recording(RecordingActivity(isCameraInUse: true)) == .camera)
        #expect(ZenModeCause.recording(RecordingActivity(microphoneUsers: [caller])) == .microphone)
        #expect(ZenModeCause.recording(RecordingActivity(microphoneUsers: [caller], isCameraInUse: true)) == .cameraAndMicrophone)
    }
}

/// Zen Mode keeps hover from revealing hidden items until it is turned off.
@MainActor
@Suite("Zen Mode hover lock", .serialized, .scratchDefaults)
struct ZenModeHoverLockTests {
    private func withManager(_ body: (MenuBarManager) throws -> Void) rethrows {
        try body(AppState().menuBarManager)
    }

    @Test("Hiding a section or rearming hover doesn't unlock hover during Zen Mode")
    func hoverStaysLocked() throws {
        try withManager { manager in
            manager.toggleZenMode()
            manager.showOnHoverAllowed = true
            #expect(!manager.showOnHoverAllowed)
        }
    }

    @Test("Leaving Zen Mode allows hover again")
    func leavingUnlocks() throws {
        try withManager { manager in
            manager.toggleZenMode()
            manager.toggleZenMode()
            #expect(manager.showOnHoverAllowed)
            manager.showOnHoverAllowed = false
            manager.showOnHoverAllowed = true
            #expect(manager.showOnHoverAllowed)
        }
    }
}
