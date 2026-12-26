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
import ThawBar

/// Keeps the Hidden items in a row after the front app's menus on every display, like a Thaw Bar that never closes.
@MainActor
final class LeadingBarManager {
    /// The menus of an app that just came forward take a moment to settle.
    private static let settleDelays: [Duration] = [.zero, .milliseconds(120), .milliseconds(400), .milliseconds(1200)]

    let store = LeadingBarStore()
    private weak var appState: AppState?
    private var panels: [CGDirectDisplayID: NSPanel] = [:]
    private var changes = Set<AnyCancellable>()
    private var contentTask: Task<Void, Never>?
    private var placeTask: Task<Void, Never>?
    /// Something changed while the bar was being placed.
    private var needsAnotherPass = false
    private var source: ThawBarItemSource?
    private var host: ThawBarAppHost?
    /// Each shade holds for the brightness it was read at.
    private var shades: [CGDirectDisplayID: ReadShade] = [:]
    private var shadeTask: Task<Void, Never>?

    isolated deinit {
        contentTask?.cancel()
        placeTask?.cancel()
        shadeTask?.cancel()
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
        host = ThawBarAppHost(appState: appState)
        source = ThawBarItemSource(appState: appState, section: .hidden, foldsKeptFolders: true) { [weak self] members, screen in
            self?.toggleFolder(members, on: screen)
        }
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .map { _ in /* Only the moment matters. */ }
            .merge(with: appState.menuBarManager.revealedSectionChanges.map { _ in })
            .merge(with: NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.activeSpaceDidChangeNotification).map { _ in })
            .merge(with: NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification).map { _ in })
            // The menu bar can be set to hide itself.
            .merge(with: NSApp.publisher(for: \.currentSystemPresentationOptions).dropFirst().map { _ in })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in
                self?.readShades()
                self?.place(settling: true)
            }
            .store(in: &changes)
        let observation = Task { [weak self, weak appState] in
            let watched = Observations { [weak self, weak appState] in
                Watched(
                    showsThawBar: appState?.navigationState.isThawBarPresented ?? false,
                    rows: NSScreen.screens.map { self?.wholeRow(on: $0) },
                    itemEdges: appState?.itemManager.managedItems.filter(\.isOnScreen).map(\.bounds.minX) ?? [],
                    brightness: NSScreen.screens.map { self?.isBright($0) },
                    shapePanels: appState.map { Set($0.appearanceManager.overlayPanels.map(ObjectIdentifier.init)) } ?? []
                )
            }
            var last: Watched?
            for await latest in watched where latest != last {
                if last?.brightness != latest.brightness { self?.readShades() }
                last = latest
                self?.place(settling: false)
            }
        }
        AnyCancellable { observation.cancel() }.store(in: &changes)
    }

    private struct Row: Equatable {
        var ids: [String]
        var widths: ThawBarRowWidths
    }

    private func wholeRow(on screen: NSScreen) -> Row? {
        guard let source, let host else { return nil }
        return Row(
            ids: source.entries(on: screen.displayID).map(\.id),
            widths: ThawBarRow.widths(of: source, host: host, on: screen)
        )
    }

    private struct Watched: Equatable {
        var showsThawBar: Bool
        var rows: [Row?]
        var itemEdges: [CGFloat]
        var brightness: [Bool?]
        /// Replaced ones start without the bar's width.
        var shapePanels: Set<ObjectIdentifier>
    }

    private struct ReadShade: Equatable {
        var shade: MenuBarIconShade
        var isBright: Bool?
    }

    private func stop() {
        changes.removeAll()
        placeTask?.cancel()
        placeTask = nil
        shadeTask?.cancel()
        shades = [:]
        Array(panels.keys).forEach(hide)
        source = nil
        host = nil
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
        let displayID = screen.displayID
        guard let room, let source, let host, !isThawBarInMenuBar(of: screen, appState) else {
            hide(displayID)
            return
        }
        let placement = LeadingBarPlacement(
            room: room,
            display: CGDisplayBounds(displayID),
            itemFrames: appState.itemManager.managedItems.filter(\.isOnScreen).map(\.bounds)
        )
        guard let fit = ThawBarRow.widths(of: source, host: host, on: screen).fit(in: placement.room.width),
              let frame = NSScreen.cocoaRect(fromCG: placement.frame(width: fit.width))
        else {
            hide(displayID)
            return
        }
        let row = ThawBarRow(source: source, host: host, section: .hidden, screen: screen, fit: fit) { [weak self] in
            self?.toggleThawBar(on: screen)
        }
        show(LeadingBarView(row: row, ink: ink(on: screen)), at: frame, on: displayID)
        extendShape(by: fit.width, on: displayID)
    }

    /// The menus' own ink. Until the icons' shade has been read, the bar's brightness stands in for it.
    private func ink(on screen: NSScreen) -> Color? {
        let isBright = isBright(screen)
        if let read = shades[screen.displayID], read.isBright == isBright { return read.shade == .dark ? .black : .white }
        return isBright.map { $0 ? .black : .white }
    }

    private func isBright(_ screen: NSScreen) -> Bool? {
        appState?.menuBarManager.averageColors[screen.displayID]?.isBright(for: screen)
    }

    private func readShades() {
        shadeTask?.cancel()
        shadeTask = Task { [weak self] in
            for screen in NSScreen.screens {
                let isBright = self?.isBright(screen)
                let shade = await MenuBarIconShade.read(displayID: screen.displayID)
                guard !Task.isCancelled, let self else { return }
                let read = shade.map { ReadShade(shade: $0, isBright: isBright) }
                if let read, shades[screen.displayID] != read {
                    shades[screen.displayID] = read
                    place(settling: false)
                }
            }
        }
    }

    /// The split shape drawn behind the menus reaches around the bar too.
    private func extendShape(by width: CGFloat, on displayID: CGDirectDisplayID) {
        for panel in appState?.appearanceManager.overlayPanels ?? [] where panel.owningScreen.displayID == displayID {
            panel.applicationMenu.barWidth = width
        }
    }

    private func toggleThawBar(on screen: NSScreen) {
        guard let bar = appState?.menuBarManager.thawBarPanel else { return }
        if bar.isVisible {
            bar.close()
        } else {
            bar.show(section: .hidden, on: screen)
        }
    }

    /// Opens a folder in a Thaw Bar under the pointer, or closes it when it is out.
    private func toggleFolder(_ members: [String], on screen: NSScreen) {
        guard let bar = appState?.menuBarManager.thawBarPanel else { return }
        if bar.isVisible, bar.presentation == .folder, bar.folderMemberIdentifiers == members, bar.screen == screen {
            bar.close()
            return
        }
        let pointer = CGRect(origin: NSEvent.mouseLocation, size: CGSize(width: 1, height: 1))
        bar.show(section: .hidden, on: screen, presentation: .folder, folderMembers: members, openedFrom: pointer)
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
        extendShape(by: 0, on: displayID)
        panel.unregisterAsMenuBarOverlay()
        panel.orderOut(nil)
    }
}

private struct LeadingBarView: View {
    let row: ThawBarRow
    /// Nil follows the system's appearance.
    let ink: Color?

    var body: some View {
        row.foregroundStyle(ink ?? .primary)
    }
}

/// Takes the first click, since the panel is never key.
private final class LeadingBarHostingView: NSHostingView<LeadingBarView> {
    override func acceptsFirstMouse(for _: NSEvent?) -> Bool {
        true
    }
}
