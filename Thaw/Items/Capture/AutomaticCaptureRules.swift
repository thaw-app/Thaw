//
//  AutomaticCaptureRules.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

/// Decides when hidden items may appear on the menu bar for their pictures without being asked.
/// A pass only starts while nobody is looking: it shows the items for a moment, and Native hiding
/// moves other icons while it does.
nonisolated enum AutomaticCaptureRules {
    /// How long the keyboard and pointer stay untouched before a pass starts.
    static let quietInterval: TimeInterval = 30
    /// The time between the end of one pass and the start of the next.
    static let spacing = Duration.seconds(300)
    /// The time after launch before the first pass, while apps still add their items to the bar.
    static let startDelay = Duration.seconds(60)

    /// Why no pass starts now.
    enum Hold: Equatable {
        case off
        case appIcons
        case noScreenRecording
        case nothingToCapture
        case displaysAsleep
        case captureRunning
        case screenLocked
        case panelOpen
        case zenMode
        case menuBarHidden
        case menuBarFull
        case tooSoon
        case inUse
        case menuOpen
        case screenShared

        /// Whether time alone can lift the hold. The others wait for a setting or the items to change.
        var liftsWithTime: Bool {
            switch self {
            case .off, .appIcons, .noScreenRecording, .nothingToCapture: false
            default: true
            }
        }
    }

    struct Conditions: Equatable {
        var isEnabled = true
        /// "Use app icons instead of live previews": no picture would be drawn.
        var usesAppIcons = false
        var mayReveal = true
        /// Whether a hidden item lacks a picture and no pass has tried it yet.
        var hasUntriedItems = true
        var displaysAwake = true
        var isCaptureRunning = false
        var isScreenLocked = false
        /// The Thaw Bar, search or a page with item pictures is on screen.
        var isPanelOpen = false
        var isZenModeActive = false
        var isMenuBarHidden = false
        /// macOS keeps items behind its overflow arrow, so a revealed item would stay there.
        var isMenuBarFull = false
        var untilEarliestPass = Duration.zero
        var secondsSinceInput = TimeInterval.infinity
    }

    /// The first reason not to start a pass, or nil when one may start.
    static func hold(for conditions: Conditions) -> Hold? {
        // In order: what only a setting or the items can change, then what passes with time.
        let obstacles: [(isPresent: Bool, hold: Hold)] = [
            (!conditions.isEnabled, .off),
            (conditions.usesAppIcons, .appIcons),
            (!conditions.mayReveal, .noScreenRecording),
            (!conditions.hasUntriedItems, .nothingToCapture),
            (!conditions.displaysAwake, .displaysAsleep),
            (conditions.isCaptureRunning, .captureRunning),
            (conditions.isScreenLocked, .screenLocked),
            (conditions.isPanelOpen, .panelOpen),
            (conditions.isZenModeActive, .zenMode),
            (conditions.isMenuBarHidden, .menuBarHidden),
            (conditions.isMenuBarFull, .menuBarFull),
            (conditions.untilEarliestPass > .zero, .tooSoon),
            (conditions.secondsSinceInput < quietInterval, .inUse),
        ]
        return obstacles.first(where: \.isPresent)?.hold
    }

    /// Whether input arrived after a pass began, which ends it: the person is back.
    static func inputInterrupts(secondsSinceInput: TimeInterval, secondsSinceStart: TimeInterval) -> Bool {
        secondsSinceInput < secondsSinceStart
    }
}
