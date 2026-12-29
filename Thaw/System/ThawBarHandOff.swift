//
//  ThawBarHandOff.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel

/// Lets an approved app that draws the Thaw Bar's items itself show them in the Thaw Bar's place.
///
/// Thaw posts a distributed notification naming the section, and the app answers by fetching the
/// items with presents=true on thaw://get-items. With no answer in time the Thaw Bar opens after
/// all, and no app is asked again until one fetches that way.
@MainActor
final class ThawBarHandOff {
    nonisolated static let presentNotification = Notification.Name("com.stonerl.Thaw.presentItems")

    static let shared = ThawBarHandOff()

    /// Approved apps whose get-items said they show the items on the notice.
    private(set) var presenters: Set<String> = []

    private let answerWait: Duration
    private let isRunning: (String) -> Bool
    private let post: (MenuBarSection.Name) -> Void
    private let now: () -> ContinuousClock.Instant

    private var lastNotice: (section: MenuBarSection.Name, time: ContinuousClock.Instant)?
    private var unanswered: Task<Void, Never>?

    init(
        answerWait: Duration = .seconds(1),
        isRunning: @escaping (String) -> Bool = { !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty },
        post: @escaping (MenuBarSection.Name) -> Void = { ThawBarHandOff.postDistributed($0) },
        now: @escaping () -> ContinuousClock.Instant = { .now }
    ) {
        self.answerWait = answerWait
        self.isRunning = isRunning
        self.post = post
        self.now = now
    }

    /// Asks a running presenter to show section. False means the Thaw Bar opens as usual; true
    /// means it stays closed, and openBar runs if no presenter fetches its items within answerWait.
    func present(_ section: MenuBarSection.Name, openBar: @escaping @MainActor () -> Void) -> Bool {
        guard presenters.contains(where: isRunning) else {
            return false
        }
        // A hover keeps arming while the section reads as hidden, so one notice covers a burst.
        if let lastNotice, lastNotice.section == section, now() - lastNotice.time < answerWait {
            return true
        }
        lastNotice = (section, now())
        post(section)
        unanswered?.cancel()
        unanswered = Task { [weak self, answerWait] in
            do { try await Task.sleep(for: answerWait) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.unanswered = nil
            self.lastNotice = nil
            self.presenters.removeAll()
            openBar()
        }
        return true
    }

    /// An approved app fetched the items. One that presents becomes a presenter, and a fetch
    /// of the noticed section answers the notice in flight.
    func noteItemsRequest(from bundleIdentifier: String, for section: MenuBarSection.Name, presents: Bool) {
        guard presents else {
            presenters.remove(bundleIdentifier)
            return
        }
        presenters.insert(bundleIdentifier)
        guard lastNotice?.section == section else { return }
        unanswered?.cancel()
        unanswered = nil
    }

    /// Whether the section was asked for and nobody has answered yet. It still reads as hidden, and a second click
    /// takes the request back.
    func isWaiting(for section: MenuBarSection.Name) -> Bool {
        unanswered != nil && lastNotice?.section == section
    }

    /// Hiding one section hides them all, so whatever was asked for is over and the next reveal is asked anew.
    func withdraw() {
        unanswered?.cancel()
        unanswered = nil
        lastNotice = nil
    }

    /// The object is the section as get-items takes it back in section=.
    private nonisolated static func postDistributed(_ section: MenuBarSection.Name) {
        DistributedNotificationCenter.default().postNotificationName(
            presentNotification,
            object: section.rawValue,
            userInfo: nil,
            deliverImmediately: true
        )
    }
}
