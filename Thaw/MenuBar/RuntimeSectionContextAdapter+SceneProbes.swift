//
//  RuntimeSectionContextAdapter+SceneProbes.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Cocoa
import MenuBarModel
import ThawAXCore
import ThawAXProvider
import ThawCapture

/// Diagnostics that log what the bar shows after a restriction change.
extension RuntimeSectionContextAdapter {
    func runSceneProbe(reason: String) async {
        // Concurrent: this probe diagnoses main-thread stalls and must not
        // cause them.
        let items = await MenuBarItemAXProvider.menuBarItemsConcurrent(option: [])
        logMenuBarAgentSequence(reason: reason, items: items)
        logThawAXSequence(reason: reason, items: items)
        logControlItemStates(reason: reason)
        await logControlItemCrops(reason: reason, items: items)
        if reason == "after-apply+250ms" {
            probeHiddenTriggerPressIfEnabled(reason: reason)
        }
    }

    private func logControlItemStates(reason: String) {
        guard let menuBarManager else { return }
        for section: MenuBarSectionName in [.visible, .hidden, .alwaysHidden] {
            guard let controlItem = menuBarManager.controlItem(withName: section) else {
                diagLog.info("controlState[\(reason)] \(section.rawValue): nil")
                continue
            }
            diagLog.info("controlState[\(reason)] \(controlItem.diagnosticStateDescription())")
        }
    }

    private func logMenuBarAgentSequence(reason: String, items: [MenuBarItem]) {
        let sequence = MenuBarItem.sortByLeadingEdge(
            items.filter { $0.tag.namespace == .menuBarAgent }
        ).map { item in
            "\(item.uniqueIdentifier) title=\(item.title ?? "nil") frame=\(NSStringFromRect(item.bounds))"
        }
        diagLog.info("menuBarAgentSequence[\(reason)] count=\(sequence.count) \(sequence.joined(separator: " | "))")
    }

    private func logThawAXSequence(reason: String, items: [MenuBarItem]) {
        let sequence = MenuBarItem.sortByLeadingEdge(
            items.filter { item in
                item.tag.namespace == .thaw || item.uniqueIdentifier.contains("Thaw.ControlItem.")
            }
        ).map { item in
            "\(item.uniqueIdentifier) title=\(item.title ?? "nil") frame=\(NSStringFromRect(item.bounds))"
        }
        diagLog.info("thawAXSequence[\(reason)] count=\(sequence.count) \(sequence.joined(separator: " | "))")
    }

    private func logControlItemCrops(reason: String, items: [MenuBarItem]) async {
        let displayID = Bridging.activeMenuBarDisplayID
        await ScreenCapture.logMenuBarHostingWindowCandidates(displayID: displayID, reason: reason)

        guard let capture = await ScreenCapture.captureMenuBarHostingWindowAsync(displayID: displayID) else {
            diagLog.warning("controlCrop[\(reason)]: hosting capture unavailable")
            return
        }

        let imageBounds = CGRect(x: 0, y: 0, width: capture.image.width, height: capture.image.height)
        for identifier in [ControlItemIdentifier.visible, .hidden] {
            guard let item = controlItem(in: items, matching: identifier) else {
                diagLog.info("controlCrop[\(reason)] id=\(identifier.rawValue): missing from fresh AX items")
                continue
            }

            let cropRect = CGRect(
                x: (item.bounds.minX - capture.windowFrame.minX) * capture.scale,
                y: (item.bounds.minY - capture.windowFrame.minY) * capture.scale,
                width: item.bounds.width * capture.scale,
                height: item.bounds.height * capture.scale
            ).integral
            let clippedCropRect = cropRect.intersection(imageBounds)
            guard !clippedCropRect.isNull,
                  !clippedCropRect.isEmpty,
                  let cropped = capture.image.cropping(to: clippedCropRect)
            else {
                diagLog.warning("controlCrop[\(reason)] id=\(identifier.rawValue) crop unavailable")
                continue
            }
            diagLog.info(
                "controlCrop[\(reason)] id=\(identifier.rawValue) " +
                    "axFrame=\(NSStringFromRect(item.bounds)) crop=\(NSStringFromRect(clippedCropRect)) " +
                    "size=\(cropped.width)x\(cropped.height) transparent=\(cropped.isTransparent())"
            )
        }
    }

    func controlItem(
        in items: [MenuBarItem],
        matching identifier: ControlItemIdentifier
    ) -> MenuBarItem? {
        items.first { item in
            item.title == identifier.rawValue ||
                item.uniqueIdentifier.hasSuffix(":\(identifier.rawValue)") ||
                item.uniqueIdentifier == identifier.rawValue
        }
    }

    private func probeHiddenTriggerPressIfEnabled(reason: String) {
        guard Defaults.bool(forKey: .diagnosticRestrictionProbeHiddenTriggerPress) else { return }
        guard let element = controlAXElement(matching: .hidden) else {
            diagLog.warning("hiddenTriggerAXPress[\(reason)]: element not found")
            return
        }

        let frame = AXHelpers.frame(for: element).map(NSStringFromRect) ?? "nil"
        let enabled = AXHelpers.enabledAttribute(element).map(String.init) ?? "nil"
        let role = AXHelpers.roleString(for: element) ?? "nil"
        let didPress = AXHelpers.press(element)
        diagLog.info(
            "hiddenTriggerAXPress[\(reason)]: didPress=\(didPress) " +
                "role=\(role) enabled=\(enabled) frame=\(frame)"
        )
    }

    private func controlAXElement(matching identifier: ControlItemIdentifier) -> AXElement? {
        guard let runningApp = NSWorkspace.shared.runningApplications.first(where: {
                  ThawMenuBarIdentity.owns(bundleIdentifier: $0.bundleIdentifier)
              }),
              let app = AXHelpers.application(for: runningApp),
              let extrasMenuBar = AXHelpers.extrasMenuBar(for: app)
        else {
            return nil
        }

        return AXHelpers.children(for: extrasMenuBar).first { child in
            resolvedAXIdentifier(for: child) == identifier.rawValue
        }
    }

    private func resolvedAXIdentifier(for element: AXElement) -> String? {
        let attributes = AXHelpers.menuBarChildAttributes(for: element)
        return attributes.identifier?.nonEmpty
            ?? attributes.children
            .compactMap { AXHelpers.descendantAttributes(for: $0).identifier?.nonEmpty }
            .first
            ?? attributes.title?.nonEmpty
    }
}
