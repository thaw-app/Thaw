//
//  ZenModeCause.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Why Zen Mode is on, as the icon pane and Settings say it. PresentationMonitor tells sharing from
/// mirroring, and RecordingWatchManager the camera from the microphone.
nonisolated enum ZenModeCause: String, Codable, Equatable, Sendable {
    case turnedOnByYou
    case screenShared
    case screenMirrored
    case camera
    case microphone
    case cameraAndMicrophone

    /// Whether the cause ends by itself. Turning Zen Mode off by hand lasts until it does; see AutomaticZenRequests.
    var isAutomatic: Bool {
        self != .turnedOnByYou
    }

    var explanation: LocalizedStringResource {
        switch self {
        case .turnedOnByYou: "Turned on by you."
        case .screenShared: "On while your screen is shared."
        case .screenMirrored: "On while your screen is mirrored."
        case .camera: "On while the camera is in use."
        case .microphone: "On while the microphone is in use."
        case .cameraAndMicrophone: "On while the camera and microphone are in use."
        }
    }

    /// What one reading of the camera and microphone asks for, or nil while both are idle.
    static func recording(_ activity: RecordingActivity) -> ZenModeCause? {
        switch (activity.isCameraInUse, !activity.microphoneUsers.isEmpty) {
        case (true, true): .cameraAndMicrophone
        case (true, false): .camera
        case (false, true): .microphone
        case (false, false): nil
        }
    }
}
