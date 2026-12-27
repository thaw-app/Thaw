//
//  PunktoAccessGuide.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Observation
import SwiftUI
import ThawUI

/// A small window under System Settings that walks the user through granting access, confirms the
/// grant, and closes. From macOS 27.3 asking adds nothing, so the user adds Punkto by hand.
@MainActor
final class PunktoAccessGuide {
    static let shared = PunktoAccessGuide()

    /// What the guide window shows, updated as the user goes.
    @Observable
    final class State {
        var pane = PunktoAccessibility.Pane.accessibility
        var steps: [Step] = []
        /// Access was granted: the guide confirms it before it closes.
        var isDone = false
    }

    nonisolated enum Step: Equatable {
        case clickAdd
        case chooseApp
        case overrideProtections
        case allow
        case clickInfo
        case turnOnEntireMac
        case findOrDrag
        case turnOnSwitch
    }

    nonisolated static let settingsBundleID = "com.apple.systempreferences"
    private static let cornerRadius: CGFloat = 16
    private static let tick = Duration.milliseconds(250)
    /// How long the confirmation stays before the guide closes.
    private static let confirmation = Duration.seconds(1.5)
    private static let fadeOut = 0.15

    private let state = State()
    private var window: NSPanel?
    /// The content, which knows its size; the backdrop around it doesn't.
    private var content: NSView?
    /// Whether the content sits on glass now.
    private var drawnWithGlass = true
    private var follow: Task<Void, Never>?
    private var patience = PunktoAccessGuidePatience()
    /// Whether the window is on screen now, so it animates in each time it comes back.
    private var isShown = false
    /// VoiceOver hears the steps once per request, not each time Settings comes back to the front.
    private var announced = false
    private var onGranted: (@MainActor () -> Void)?

    /// Opens System Settings at the right section with the guide under it. `granted` runs once
    /// Punkto has full access and the guide has said so.
    func present(onGranted granted: @escaping @MainActor () -> Void) {
        PunktoModel.log.info("access guide: shown")
        onGranted = granted
        state.isDone = false
        announced = false
        PunktoAccessibility.openSettings()
        update()
        if window == nil {
            window = makeWindow()
            isShown = false
        }
        patience = PunktoAccessGuidePatience()
        follow?.cancel()
        follow = Task { [weak self] in
            while !Task.isCancelled {
                self?.followSettings()
                try? await Task.sleep(for: Self.tick)
            }
        }
    }

    func close() {
        follow?.cancel()
        follow = nil
        guard let window else { return }
        self.window = nil
        content = nil
        isShown = false
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeOut
            window.animator().alphaValue = 0
        }
        Task {
            try? await Task.sleep(for: .seconds(Self.fadeOut))
            window.close()
        }
    }

    private func update() {
        state.pane = PunktoAccessibility.pane()
        state.steps = Self.steps(for: state.pane, limited: PunktoAccessibility.isLimited)
    }

    private func followSettings() {
        guard !PunktoAccessibility.isGranted else {
            finish()
            return
        }
        guard let window else { return }
        let frame = Self.settingsWindowFrame()
        // Only over Settings: another app in front would have the guide floating over it.
        let isInFront = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.settingsBundleID
        guard let frame, isInFront else {
            hide(window)
            switch patience.count(frame == nil ? .missing : .behind) {
            case .noWindow:
                PunktoModel.log.info("access guide: closed, no Settings window")
                close()
            case .notInFront:
                PunktoModel.log.info("access guide: closed, Settings not in front")
                close()
            case nil:
                break
            }
            return
        }
        patience.count(.inFront)
        update()
        matchGlass(window)
        place(window, below: frame)
        guard !isShown else { return }
        isShown = true
        PanelEntrance.present(window)
        if !announced {
            announced = true
            announce(([Self.title(for: state.pane, steps: state.steps)] + state.steps.map(Self.text(for:))).joined(separator: " "))
        }
    }

    /// Confirms the grant in place, then closes and hands back to Punkto.
    private func finish() {
        PunktoModel.log.info("access guide: closed, access granted")
        follow?.cancel()
        follow = nil
        let granted = onGranted
        onGranted = nil
        guard let window, isShown, let frame = Self.settingsWindowFrame() else {
            close()
            granted?()
            return
        }
        state.isDone = true
        announce(Self.doneText)
        // The confirmation is shorter than the steps; the guide stays centered under Settings.
        DispatchQueue.main.async { [weak self] in
            self?.place(window, below: frame)
        }
        Task { [weak self] in
            try? await Task.sleep(for: Self.confirmation)
            self?.close()
            granted?()
        }
    }

    private func hide(_ window: NSWindow) {
        window.orderOut(nil)
        isShown = false
    }

    private func place(_ window: NSWindow, below frame: CGRect) {
        let size = content?.fittingSize ?? window.frame.size
        let visible = NSScreen.screens.first { $0.frame.contains(NSPoint(x: frame.midX, y: frame.midY)) }?.visibleFrame
            ?? NSScreen.main?.visibleFrame ?? frame
        window.setFrame(NSRect(origin: Self.origin(below: frame, size: size, in: visible), size: size), display: true)
        // The backdrop sits in a clipping container that doesn't resize it.
        window.contentView?.subviews.first?.frame = window.contentView?.bounds ?? .zero
    }

    /// The guide never takes focus, so VoiceOver would otherwise not read it.
    private func announce(_ text: String) {
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )
    }

    /// The glass can be turned off in Punkto while the guide is open.
    private func matchGlass(_ window: NSWindow) {
        let usesGlass = PunktoSettings.usesGlass(in: .standard)
        guard usesGlass != drawnWithGlass else { return }
        fill(window, usesGlass: usesGlass)
    }

    private func fill(_ window: NSWindow, usesGlass: Bool) {
        let host = NSHostingView(rootView: PunktoAccessGuideView(state: state, close: { [weak self] in self?.close() }))
        host.sizingOptions = [.intrinsicContentSize]
        window.contentView = PunktoPanelWindow.backdrop(around: host, cornerRadius: Self.cornerRadius, usesGlass: usesGlass)
        content = host
        drawnWithGlass = usesGlass
    }

    private func makeWindow() -> NSPanel {
        let panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: true
        )
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovable = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient]
        fill(panel, usesGlass: PunktoSettings.usesGlass(in: .standard))
        return panel
    }
}

/// What the guide says, shared by the window and VoiceOver.
extension PunktoAccessGuide {
    nonisolated static var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "Punkto"
    }

    nonisolated static func title(for pane: PunktoAccessibility.Pane, steps: [Step], name: String = appName) -> String {
        switch pane {
        case .protectionOverride where steps.contains(.clickInfo): String(localized: "Let \(name) control your entire Mac", bundle: .module)
        case .protectionOverride: String(localized: "Add \(name) to System & App Protection Override", bundle: .module)
        case .deviceControl, .accessibility: String(localized: "Turn on \(name)", bundle: .module)
        }
    }

    nonisolated static func text(for step: Step) -> String {
        text(for: step, name: appName)
    }

    nonisolated static func text(for step: Step, name: String) -> String {
        switch step {
        case .clickAdd: String(localized: "Click + below the list.", bundle: .module)
        case .chooseApp: String(localized: "Choose \(name).", bundle: .module)
        case .overrideProtections: String(localized: "Choose Override System Protections, not Choose Apps.", bundle: .module)
        case .allow: String(localized: "Allow it, and enter your password if macOS asks.", bundle: .module)
        case .clickInfo: String(localized: "Click ⓘ next to \(name).", bundle: .module)
        case .turnOnEntireMac: String(localized: "Turn on Control Your Entire Mac and All Apps.", bundle: .module)
        case .findOrDrag: String(localized: "Find \(name) in the list, or drag it there from below.", bundle: .module)
        case .turnOnSwitch: String(localized: "Turn on its switch.", bundle: .module)
        }
    }

    nonisolated static var doneText: String {
        doneText(name: appName)
    }

    nonisolated static func doneText(name: String) -> String {
        String(localized: "\(name) can now see your menu bar.", bundle: .module)
    }
}

/// The parts that don't touch the screen.
extension PunktoAccessGuide {
    nonisolated static func steps(for pane: PunktoAccessibility.Pane, limited: Bool) -> [Step] {
        switch pane {
        case .protectionOverride where limited: [.clickInfo, .turnOnEntireMac]
        case .protectionOverride: [.clickAdd, .chooseApp, .overrideProtections, .allow]
        case .deviceControl, .accessibility: [.findOrDrag, .turnOnSwitch]
        }
    }

    /// Centered under the Settings window, or over its bottom edge when the screen ends first.
    nonisolated static func origin(below settings: CGRect, size: CGSize, in visible: CGRect, gap: CGFloat = 10) -> CGPoint {
        let x = min(max(settings.midX - size.width / 2, visible.minX + gap), visible.maxX - gap - size.width)
        let below = settings.minY - gap - size.height
        let y = below >= visible.minY ? below : settings.minY + gap
        return CGPoint(x: x, y: y)
    }

    /// The window list measures from the main display's top-left; AppKit from its bottom-left.
    nonisolated static func appKitFrame(fromWindowList bounds: CGRect, mainDisplayHeight: CGFloat) -> CGRect {
        CGRect(x: bounds.minX, y: mainDisplayHeight - bounds.maxY, width: bounds.width, height: bounds.height)
    }

    /// The frontmost System Settings window on screen. The window list gives bounds without any permission.
    static func settingsWindowFrame() -> CGRect? {
        guard let settings = NSRunningApplication.runningApplications(withBundleIdentifier: settingsBundleID).first,
              let mainDisplay = NSScreen.screens.first?.frame,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
              as? [[String: Any]]
        else { return nil }
        for info in windows {
            guard info[kCGWindowOwnerPID as String] as? pid_t == settings.processIdentifier,
                  info[kCGWindowLayer as String] as? Int == 0,
                  let bounds = (info[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) }),
                  bounds.width > 200, bounds.height > 200
            else { continue }
            return appKitFrame(fromWindowList: bounds, mainDisplayHeight: mainDisplay.height)
        }
        return nil
    }
}

/// When the guide stops waiting for System Settings, counted in ticks of a quarter second.
nonisolated struct PunktoAccessGuidePatience {
    enum Sighting {
        case inFront
        case behind
        case missing
    }

    enum GiveUp: Equatable {
        case noWindow
        case notInFront
    }

    /// Ten seconds without a Settings window: Settings closed, or never opened.
    static let withoutWindow = 40
    /// Five minutes with Settings behind other apps: long enough to read something elsewhere.
    static let outOfFront = 1200

    private var ticksWithoutWindow = 0
    private var ticksOutOfFront = 0

    /// Counts one tick, and says why the guide gives up, or nil while it waits.
    @discardableResult
    mutating func count(_ sighting: Sighting) -> GiveUp? {
        ticksWithoutWindow = sighting == .missing ? ticksWithoutWindow + 1 : 0
        ticksOutOfFront = sighting == .inFront ? 0 : ticksOutOfFront + 1
        if ticksWithoutWindow > Self.withoutWindow { return .noWindow }
        if ticksOutOfFront > Self.outOfFront { return .notInFront }
        return nil
    }
}
