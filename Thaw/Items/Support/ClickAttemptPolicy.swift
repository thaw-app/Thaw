//
//  ClickAttemptPolicy.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation

/// The decisions behind one menu bar item click: how many synthetic attempts the owner gets,
/// what a quiet press that did not open anything means, and what follows a failed attempt.
///
/// The click itself posts events and reads the bar, so it can only run against a live menu
/// bar. These functions take plain inputs and return the decision, so the caller only acts
/// on it.
enum ClickAttemptPolicy {
    /// How many synthetic click attempts an item gets.
    ///
    /// An owner already known to ignore synthetic events gets one attempt instead of
    /// several. Retrying it only repeats the cursor warp that the user sees as the item
    /// jittering, and the extra attempts have never been what makes such an owner answer.
    /// A caller asking for no attempts still gets one.
    static func attemptBudget(ownerUnresponsive: Bool, maxAttempts: Int) -> Int {
        ownerUnresponsive ? 1 : max(1, maxAttempts)
    }

    /// What to do with a quiet press that did not fail outright.
    enum PressOutcome: Equatable {
        /// The owner reacted: the click is done.
        case opened
        /// The owner took the press and showed nothing, and the caller does not need a
        /// reaction: return as it is rather than toggle the item a second time.
        case acceptWithoutReaction
        /// The owner took the press and showed nothing, and the caller needs a reaction: post
        /// a real click.
        case postRealClick
    }

    /// Judges the result of a press made without synthesizing events.
    static func pressOutcome(didReact: Bool, requireObservedReaction: Bool) -> PressOutcome {
        if didReact {
            return .opened
        }
        return requireObservedReaction ? .postRealClick : .acceptWithoutReaction
    }

    /// How to open an item that macOS draws in the menu bar with a left click.
    enum ShownItemOpening: Equatable {
        /// Press it and accept the press, also when nothing is seen opening.
        case pressOnly
        /// Press it, and click it for real when nothing is seen opening.
        case pressThenClick
        /// Click it for real without pressing it first.
        case clickOnly
    }

    /// Chooses how to open a shown item from the method learned for it.
    ///
    /// Some apps take an Accessibility press and open nothing, such as one whose status item
    /// button has no action and opens its window from a mouse-down monitor. Only a real click
    /// opens those, so a press nobody saw working is followed by one, unless the item has shown
    /// that it never opens anything.
    static func shownItemOpening(learned: ConcealedItemOpenMethod?) -> ShownItemOpening {
        switch learned {
        case .pressInPlace: .pressOnly
        case .revealAndClick: .clickOnly
        case .revealAndPress, .showMenuInPlace, nil: .pressThenClick
        }
    }

    /// What a left click on a shown item teaches for its next opening.
    ///
    /// - Parameters:
    ///   - pressReacted: Whether the press was seen working, which includes closing one of the
    ///     owner's windows; nil when there was no press, or it did not land.
    ///   - clickReacted: Whether the real click was seen working; nil when no click was posted, or
    ///     posting it failed.
    /// - Returns: The real click when it opened the item. A quiet opening when the press landed and
    ///   neither it nor the click opened anything: the item may act without opening a window, so
    ///   the click only undid what the press did. LearnedOpenMethods presses such an item alone
    ///   only after a second quiet opening in a row. Anything else ends a run of either kind.
    static func shownItemLesson(pressReacted: Bool?, clickReacted: Bool?) -> ShownItemLesson {
        if clickReacted == true {
            return .neededRealClick
        }
        return pressReacted == false && clickReacted == false ? .quietOpening : .endsRuns
    }

    /// How soon after a press an app quitting is put down to the press. PixelSnap 2 was gone 45 ms
    /// after one.
    static let pressEndedAppWindow: Duration = .seconds(1)

    /// Whether a pressed item's app that quit now was ended by the press: it quit within
    /// pressEndedAppWindow of it. Short, so choosing Quit in the menu the press opened doesn't count.
    static func pressEndedApp(pressedAt: ContinuousClock.Instant, now: ContinuousClock.Instant = .now) -> Bool {
        pressedAt.duration(to: now) <= pressEndedAppWindow
    }

    /// Whether a press or click closed one of the owner's windows: one on screen before it is gone
    /// after. Closing an open menu puts up no new window, so the reaction check reads it as
    /// nothing: a real click after such a press would open the menu again, and such a click would
    /// count as a quiet opening.
    static func closedAWindow(before: Set<CGWindowID>, after: Set<CGWindowID>) -> Bool {
        !before.isSubset(of: after)
    }

    /// The menus a second click has to take off the screen, or nil when no menu an earlier click
    /// opened is still up. Every menu the owner shows counts: the one recorded can be a submenu of
    /// a menu that was already open, and a submenu closing alone does not close that menu.
    static func menusToClose(opened: Set<CGWindowID>?, onScreen: Set<CGWindowID>) -> Set<CGWindowID>? {
        guard let opened, !opened.isDisjoint(with: onScreen) else { return nil }
        return onScreen
    }

    /// Why a click attempt failed, as far as the retry decision cares.
    enum AttemptFailure: Equatable {
        /// The failure was thrown by the event path.
        /// - indicatesUnresponsiveOwner: Whether it says the owner stayed silent.
        case event(indicatesUnresponsiveOwner: Bool)
        /// Anything else, such as a cancellation or an error from another layer.
        case other
    }

    /// What to do after a failed click attempt.
    struct AfterFailure: Equatable {
        /// Wait and try again. When false the attempts are spent and the failure ends the click.
        let retries: Bool
        /// Whether to mark the owner unresponsive before the failure is thrown.
        let recordsUnresponsiveOwner: Bool
        /// Whether to throw the catch-all error instead of the failure itself, because it did
        /// not come from the event path.
        let reportsCannotComplete: Bool

        static let retry = AfterFailure(
            retries: true, recordsUnresponsiveOwner: false, reportsCannotComplete: false
        )
    }

    /// Decides what follows a failed attempt.
    ///
    /// Only the last attempt's failure is reported or recorded. Earlier ones are retried
    /// whatever they were, so one slow owner does not get marked on its first miss.
    static func afterFailure(attempt: Int, budget: Int, failure: AttemptFailure) -> AfterFailure {
        guard attempt >= budget else {
            return .retry
        }
        switch failure {
        case let .event(indicatesUnresponsiveOwner):
            return AfterFailure(
                retries: false, recordsUnresponsiveOwner: indicatesUnresponsiveOwner, reportsCannotComplete: false
            )
        case .other:
            return AfterFailure(retries: false, recordsUnresponsiveOwner: false, reportsCannotComplete: true)
        }
    }
}

extension MenuBarItemManager.EventError {
    /// This error as the retry decision sees it.
    var attemptFailure: ClickAttemptPolicy.AttemptFailure {
        .event(indicatesUnresponsiveOwner: indicatesUnresponsiveOwner)
    }
}
