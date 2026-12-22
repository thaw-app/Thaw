//
//  RecordingWatchPolicyTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Testing
@testable import Thaw

/// RecordingWatchPolicy is the whole of what the watcher decides, the
/// rest is CoreAudio reads and a capsule, so the edge handling is pinned
/// here rather than left to a live microphone.
@Suite("Recording watch policy")
struct RecordingWatchPolicyTests {
    private static func activity(_ users: [pid_t: String] = [:], camera: Bool = false) -> RecordingActivity {
        RecordingActivity(
            microphoneUsers: users.sorted { $0.key < $1.key }.map { pid, name in
                MicrophoneUser(processIdentifier: pid, bundleIdentifier: "com.example.\(name)", name: name)
            },
            isCameraInUse: camera
        )
    }

    @Test(
        "Only what newly starts recording is announced",
        arguments: [
            (activity(), activity(), []),
            (activity(), activity([42: "Zoom"]), [.microphoneOn(app: "Zoom")]),
            (activity(), activity(camera: true), [.cameraOn]),
            (activity(), activity([42: "Zoom"], camera: true), [.microphoneOn(app: "Zoom"), .cameraOn]),
            (activity([42: "Zoom"], camera: true), activity([42: "Zoom"], camera: true), []),
            (activity([42: "Zoom"]), activity(), []),
            (activity(camera: true), activity(), []),
            (activity([42: "Zoom"]), activity([42: "Zoom", 77: "Droppy"]), [.microphoneOn(app: "Droppy")]),
            (activity([42: "Zoom", 77: "Droppy"]), activity([42: "Zoom"]), []),
            // The diff is keyed on the PID, not the name or bundle identifier: two copies of one app
            // are two announcements, and a relaunch is a fresh one.
            (activity([42: "Zoom"]), activity([99: "Zoom"]), [.microphoneOn(app: "Zoom")]),
        ] as [(RecordingActivity, RecordingActivity, [RecordingWatchAnnouncement])]
    )
    func announcements(from previous: RecordingActivity, to current: RecordingActivity, expected: [RecordingWatchAnnouncement]) {
        #expect(RecordingWatchPolicy.announcements(from: previous, to: current) == expected)
    }

    // MARK: - Idle

    @Test("Activity is idle only when neither device is in use")
    func idlenessCoversBothDevices() {
        #expect(RecordingActivity().isIdle)
        #expect(!RecordingActivity(isCameraInUse: true).isIdle)
        #expect(!Self.activity([42: "Zoom"]).isIdle)
    }

    // MARK: - Alerts switch

    @Test("The alerts follow the saved switch while they are available")
    func alertsFollowTheSwitch() {
        #expect(RecordingWatchPolicy.alertsAvailable)
        #expect(RecordingWatchPolicy.alertsOn(saved: true))
        #expect(!RecordingWatchPolicy.alertsOn(saved: true, available: false))
        #expect(RecordingWatchPolicy.alertsOn(saved: true, available: true))
        #expect(!RecordingWatchPolicy.alertsOn(saved: false, available: true))
    }

    @Test("The devices are read for the alerts or for Zen Mode, and not for neither")
    func samplesForEitherUse() {
        #expect(RecordingWatchPolicy.shouldSample(alerts: false, zenMode: true))
        #expect(RecordingWatchPolicy.shouldSample(alerts: true, zenMode: false))
        #expect(!RecordingWatchPolicy.shouldSample(alerts: false, zenMode: false))
    }
}
