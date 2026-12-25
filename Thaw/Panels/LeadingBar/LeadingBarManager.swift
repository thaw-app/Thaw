//
//  LeadingBarManager.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Combine
import MenuBarModel
import SwiftUI

/// Keeps a bar with the user's profiles and shortcuts after the front app's menus on every display.
@MainActor
final class LeadingBarManager {
    /// The menus of an app that just came forward take a moment to settle.
    private static let settleDelays: [Duration] = [.zero, .milliseconds(120), .milliseconds(400), .milliseconds(1200)]

    let store = LeadingBarStore()
    private var runner = CustomItemActionRunner()
    private weak var appState: AppState?
    private var panels: [CGDirectDisplayID: NSPanel] = [:]
    private var changes = Set<AnyCancellable>()
    private var contentTask: Task<Void, Never>?
    private var placeTask: Task<Void, Never>?
    /// Something changed while the bar was being placed.
    private var needsAnotherPass = false
    private let diagLog = DiagLog(category: "LeadingBar")

    isolated deinit {
        contentTask?.cancel()
        placeTask?.cancel()
    }

    func performSetup(with appState: AppState) {
        self.appState = appState
        contentTask = Task { [weak self] in
            for await isEnabled in Observations({ [weak self] in self?.store.contents.isEnabled ?? false }) {
                guard let self else { return }
                if isEnabled { start() } else { stop() }
            }
        }
    }

    /// Whether the pointer, in AppKit screen coordinates, is over the bar.
    func contains(_ point: CGPoint) -> Bool {
        panels.values.contains { $0.isVisible && $0.frame.contains(point) }
    }

    /// Its place in the menu bar is free again, though the Thaw Bar may stay open below.
    func thawBarLeftMenuBar() {
        guard !changes.isEmpty else { return }
        place(settling: false)
    }

    private func start() {
        guard changes.isEmpty, let appState else { return }
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .map { _ in /* Only the moment matters. */ }
            .merge(with: appState.menuBarManager.revealedSectionChanges.map { _ in })
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification).map { _ in })
            .merge(with: NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification).map { _ in })
            // The menu bar can be set to hide itself.
            .merge(with: NSApp.publisher(for: \.currentSystemPresentationOptions).dropFirst().map { _ in })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.place(settling: true) }
            .store(in: &changes)
        let observation = Task { [weak self, weak appState] in
            let watched = Observations { [weak self, weak appState] in
                Watched(
                    contents: self?.store.contents,
                    showsThawBar: appState?.navigationState.isThawBarPresented ?? false,
                    hasProfiles: appState?.profilesFeature.isOn ?? false,
                    profiles: appState?.profileManager.profiles ?? [],
                    activeProfileID: appState?.profileManager.activeProfileID,
                    itemEdges: appState?.itemManager.managedItems.filter(\.isOnScreen).map(\.bounds.minX) ?? [],
                    brightness: NSScreen.screens.map { screen in
                        appState?.menuBarManager.averageColors[screen.displayID]?.isBright(for: screen)
                    }
                )
            }
            var last: Watched?
            for await latest in watched where latest != last {
                last = latest
                self?.place(settling: false)
            }
        }
        AnyCancellable { observation.cancel() }.store(in: &changes)
    }

    private struct Watched: Equatable {
        var contents: LeadingBarContents?
        var showsThawBar: Bool
        var hasProfiles: Bool
        var profiles: [ProfileMetadata]
        var activeProfileID: UUID?
        var itemEdges: [CGFloat]
        var brightness: [Bool?]
    }

    private func stop() {
        changes.removeAll()
        placeTask?.cancel()
        placeTask = nil
        Array(panels.keys).forEach(hide)
    }

    private func place(settling: Bool) {
        guard settling || placeTask == nil else {
            needsAnotherPass = true
            return
        }
        placeTask?.cancel()
        placeTask = Task { [weak self] in
            for delay in settling ? Self.settleDelays : [.zero] {
                if delay > .zero { try? await Task.sleep(for: delay) }
                guard !Task.isCancelled else { return }
                self?.needsAnotherPass = false
                await self?.placeNow()
            }
            while !Task.isCancelled, self?.needsAnotherPass == true {
                self?.needsAnotherPass = false
                await self?.placeNow()
            }
            guard !Task.isCancelled else { return }
            self?.placeTask = nil
        }
    }

    private func placeNow() async {
        guard let appState else { return }
        let screens = NSScreen.screens
        for gone in Set(panels.keys).subtracting(screens.map(\.displayID)) {
            hide(gone)
        }
        for screen in screens {
            let room = await ThawBarMenuBarRoom.read(on: screen, appState: appState)
            guard !Task.isCancelled else { return }
            place(on: screen, in: room, appState: appState)
        }
    }

    private func place(on screen: NSScreen, in room: ThawBarMenuBarRoom?, appState: AppState) {
        guard let room, !isThawBarInMenuBar(of: screen, appState) else {
            hide(screen.displayID)
            return
        }
        let placement = LeadingBarPlacement.find(
            room: room,
            display: CGDisplayBounds(screen.displayID),
            itemFrames: appState.itemManager.managedItems.filter(\.isOnScreen).map(\.bounds),
            contents: store.contents,
            profiles: appState.profilesFeature.isOn ? appState.profileManager.profiles : [],
            activeProfileID: appState.profileManager.activeProfileID
        )
        guard let placement, let frame = NSScreen.cocoaRect(fromCG: placement.frame) else {
            hide(screen.displayID)
            return
        }
        let view = LeadingBarView(
            fit: placement.fit,
            profiles: placement.profiles,
            activeProfileID: placement.activeProfileID,
            shortcuts: placement.shortcuts,
            isBarBright: appState.menuBarManager.averageColors[screen.displayID]?.isBright(for: screen),
            resolver: runner.resolver,
            applyProfile: { [weak self] in self?.applyProfile($0) },
            run: { [weak self] in self?.run($0) }
        )
        show(view, at: frame, on: screen.displayID)
    }

    /// The Thaw Bar takes the same place while it is open in the menu bar.
    private func isThawBarInMenuBar(of screen: NSScreen, _ appState: AppState) -> Bool {
        appState.menuBarManager.thawBarPanelIfCreated.map { $0.isVisible && $0.isInMenuBar && $0.screen == screen } ?? false
    }

    private func show(_ view: LeadingBarView, at frame: NSRect, on displayID: CGDirectDisplayID) {
        let panel = panels[displayID] ?? NSPanel.menuBarOverlay(opaque: false, absorbsClicks: true, sharingType: .readOnly)
        if let host = panel.contentView as? LeadingBarHostingView {
            host.rootView = view
        } else {
            panel.contentView = LeadingBarHostingView(rootView: view)
        }
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
        }
        guard !panel.isVisible else { return }
        panel.orderFrontRegardless()
        panel.registerAsMenuBarOverlay()
        panels[displayID] = panel
    }

    private func hide(_ displayID: CGDirectDisplayID) {
        guard let panel = panels.removeValue(forKey: displayID) else { return }
        panel.unregisterAsMenuBarOverlay()
        panel.orderOut(nil)
    }

    private func applyProfile(_ id: UUID) {
        guard let appState, appState.profileManager.layoutTask == nil, id != appState.profileManager.activeProfileID else { return }
        do {
            try appState.profileManager.switchToProfile(id: id, on: appState)
        } catch {
            diagLog.error("Could not apply profile \(id): \(error)")
            NSAlert(error: error).runModal()
        }
    }

    private func run(_ shortcut: CustomItemAction) {
        if !runner.run(shortcut) {
            diagLog.error("Could not find what a \(shortcut.kind.rawValue) shortcut opens")
        }
    }
}

/// Takes the first click, since the panel is never key.
private final class LeadingBarHostingView: NSHostingView<LeadingBarView> {
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        true
    }
}
