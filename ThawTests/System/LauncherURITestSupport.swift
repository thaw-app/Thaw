//
//  LauncherURITestSupport.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import Testing
@testable import Thaw
import ThawUI

/// Parent of every suite that swaps the response delivery hooks, so none of
/// them runs while another has its own capture installed.
@Suite("Settings URI responses", .serialized)
enum SettingsURIResponseSuites {}

/// Records the responses SettingsURIHandler would send instead of sending them:
/// no URL is opened and nothing reaches the distributed notification center.
@MainActor
final class URIDeliveryCapture {
    private(set) var openedURLs = [URL]()
    /// The sender each opened callback answers, nil for a public read, in the order of openedURLs.
    private(set) var openedRecipients = [SettingsURISender?]()
    private(set) var broadcasts = [String]()
    var openSucceeds = true

    func run<T>(_ body: () async throws -> T) async rethrows -> T {
        let previousOpen = SettingsURIHandler.openCallbackURL
        let previousPost = SettingsURIHandler.postBroadcastJSON
        SettingsURIHandler.openCallbackURL = { [self] url, recipient in
            openedURLs.append(url)
            openedRecipients.append(recipient)
            return openSucceeds
        }
        SettingsURIHandler.postBroadcastJSON = { [self] json in
            broadcasts.append(json)
        }
        defer {
            SettingsURIHandler.openCallbackURL = previousOpen
            SettingsURIHandler.postBroadcastJSON = previousPost
        }
        return try await body()
    }

    /// Reads a setting over a callback and decodes the response.
    static func response(reading key: String?, display: String? = nil) async throws -> [String: Any] {
        let capture = URIDeliveryCapture()
        let sent = await capture.run {
            SettingsURIHandler.handleGet(key: key, displayUUID: display, callback: "floe://thaw-response", broadcast: false, requestId: "req", recipient: nil)
        }
        #expect(sent)
        return try capture.callbackResponse()
    }

    /// The response a callback receiver would decode from the data parameter.
    func callbackResponse(at index: Int = 0) throws -> [String: Any] {
        try #require(openedURLs.count > index, "No callback was opened")
        let components = try #require(URLComponents(url: openedURLs[index], resolvingAgainstBaseURL: false))
        let json = try #require(components.queryItems?.first { $0.name == "data" }?.value)
        return try Self.object(json)
    }

    func broadcastResponse(at index: Int = 0) throws -> [String: Any] {
        try #require(broadcasts.count > index, "Nothing was broadcast")
        return try Self.object(broadcasts[index])
    }

    private static func object(_ json: String) throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }
}

/// A launcher environment whose state the test sets and whose calls it can count.
@MainActor
final class FakeLauncherEnvironment {
    struct ApplyFailure: Error {}

    var hasPermission = true
    var items = [LauncherURIPayload.Item]()
    var profiles = [ProfileMetadata]()
    var activeProfileID: UUID?
    var profilesOn = true
    var activationOutcome = MenuBarItemActivationOutcome.completed(reactionObserved: true)
    /// Whether the layout half ran; nil makes the apply throw.
    var applyLayoutRan: Bool? = true
    var moveOutcome: (LayoutBatchMove) -> LayoutBatchMoveOutcome = { _ in .refused(.moveRefused) }
    var thawBar = PartnerItemsEnvironment(source: { _ in FakeThawBarSource() }, display: { _ in 1 }, callbackApp: { _, _ in nil })

    private(set) var itemReads = 0
    private(set) var profileReads = 0
    private(set) var appearanceReads = 0
    private(set) var activatedIdentifiers = [String]()
    private(set) var appliedProfileIDs = [UUID]()
    private(set) var moves = [LayoutBatchMove]()

    let appearance = SharedAppearance(
        configuration: .defaultConfiguration,
        shapeKind: .notch,
        hasRoundedShape: true,
        isDark: true
    )
    let beam = SearchFieldBeam.ocean

    var environment: SettingsURIHandler.LauncherEnvironment {
        SettingsURIHandler.LauncherEnvironment(
            hasAccessibilityPermission: { self.hasPermission },
            items: {
                self.itemReads += 1
                return self.items
            },
            appearance: {
                self.appearanceReads += 1
                return self.appearance
            },
            beam: { self.beam },
            profiles: {
                self.profileReads += 1
                return self.profiles
            },
            activeProfileID: { self.activeProfileID },
            profilesOn: { self.profilesOn },
            activateItem: { identifier in
                self.activatedIdentifiers.append(identifier)
                return self.activationOutcome
            },
            applyProfile: { profileID in
                self.appliedProfileIDs.append(profileID)
                guard let ran = self.applyLayoutRan else { throw ApplyFailure() }
                return ran
            },
            moveItems: { command in
                self.moves.append(command)
                return self.moveOutcome(command)
            },
            thawBar: thawBar
        )
    }

    @discardableResult
    func addProfile(named name: String, active: Bool = false) -> UUID {
        let id = UUID()
        profiles.append(ProfileMetadata(id: id, name: name, createdAt: .distantPast, modifiedAt: .distantPast))
        if active {
            activeProfileID = id
        }
        return id
    }

    /// Sends one thaw:// URL through the handler and returns what it delivered.
    func send(_ string: String) async throws -> URIDeliveryCapture {
        let url = try #require(URL(string: string))
        let request = try #require(LauncherURIRequest(url: url))
        let capture = URIDeliveryCapture()
        await capture.run {
            await SettingsURIHandler.handleLauncherRequest(request, sender: SettingsURISender(bundleIdentifier: "com.example.launcher", teamIdentifier: nil, codeHash: nil), environment: environment)
        }
        return capture
    }
}

/// A Thaw Bar source whose entries and pictures the test sets, recording what it is asked to open.
@MainActor
final class FakeThawBarSource: ThawBarSource {
    struct Open: Equatable {
        let id: String
        let button: CGMouseButton
        let display: CGDirectDisplayID
    }

    var listed = [ThawBarEntry]()
    var pictures = [String: MenuBarItemDisplayImage]()
    var hasFoundItems = true
    var canShowPictures = true
    var opens = true
    var canReorder = false
    private(set) var opened = [Open]()

    init(_ items: [MenuBarItem] = []) {
        listed = items.map(ThawBarEntry.init)
    }

    func entries(on _: CGDirectDisplayID) -> [ThawBarEntry] {
        listed
    }

    func picture(for entry: ThawBarEntry) -> MenuBarItemDisplayImage? {
        pictures[entry.id]
    }

    func open(_ entry: ThawBarEntry, with button: CGMouseButton, on display: CGDirectDisplayID) async -> Bool {
        opened.append(Open(id: entry.id, button: button, display: display))
        return opens
    }

    func menu(for _: ThawBarEntry) -> NSMenu? {
        nil
    }

    func name(for entry: ThawBarEntry) -> String {
        entry.item.title ?? entry.id
    }

    func reorder(_ entry: ThawBarEntry, nextTo target: ThawBarEntry, after: Bool) -> Bool {
        guard canReorder, let order = ThawBarItemSource.reordered(listed.map(\.item), moving: entry.id, nextTo: target.id, after: after) else { return false }
        listed = order.map(ThawBarEntry.init)
        return true
    }

    var emptyState: ThawBarEmptyState? {
        nil
    }

    var failureAction: ThawBarAction? {
        nil
    }
}
