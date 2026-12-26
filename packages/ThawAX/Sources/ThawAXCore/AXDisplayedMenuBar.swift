//
//  AXDisplayedMenuBar.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import ApplicationServices

/// A child of an application's menu bar: a title, or on macOS 27 also a status item's host.
public struct AXMenuBarChild: Codable, Sendable, Equatable {
    /// Nil when the child did not answer.
    public var role: String?
    /// Read for titles only.
    public var frame: CGRect?
    public var isEnabled: Bool

    public init(role: String?, frame: CGRect?, isEnabled: Bool) {
        self.role = role
        self.frame = frame
        self.isEnabled = isEnabled
    }

    public var isTitle: Bool {
        role == kAXMenuBarItemRole || role == kAXMenuItemRole
    }
}

/// Reads the application menu bar a display shows. Not for the main process: the menu bar may be its own,
/// which AppKit answers on the calling thread.
public enum AXDisplayedMenuBar {
    /// More children than any app's menu bar has; past it the read is not attempted.
    public static let childLimit = 64
    /// For the whole read. With one message still out it ends well before the pointer reads' timeout.
    static let budget = Duration.milliseconds(300)

    /// The children of the menu bar under point or, without one, of ownerPID's. Nil when they could not all be read.
    public static func children(at point: CGPoint, ownerPID: pid_t?, messagingTimeout: Float = AXPrimitives.defaultMessagingTimeout) -> [AXMenuBarChild]? {
        let deadline = ContinuousClock.now + budget
        var menuBar = AXPrimitives.hitTestElement(at: point, messagingTimeout: messagingTimeout)
            .flatMap { bar(holding: $0, messagingTimeout: messagingTimeout, until: deadline) }
        if menuBar == nil, let ownerPID, ContinuousClock.now < deadline {
            let app = AXUIElementCreateApplication(ownerPID)
            AXUIElementSetMessagingTimeout(app, messagingTimeout)
            menuBar = AXPrimitives.elementAttribute(app, kAXMenuBarAttribute)
        }
        guard let menuBar, ContinuousClock.now < deadline else { return nil }
        // Elements read from another take the system's default of several seconds.
        AXUIElementSetMessagingTimeout(menuBar, messagingTimeout)
        return read(AXPrimitives.children(of: menuBar), until: deadline) { child(of: $0, messagingTimeout: messagingTimeout, until: deadline) }
    }

    /// Nil past the limit or the deadline: a missing title would pass the next one off as the Apple menu.
    static func read<Element>(
        _ elements: [Element],
        until deadline: ContinuousClock.Instant,
        now: () -> ContinuousClock.Instant = { .now },
        child: (Element) -> AXMenuBarChild
    ) -> [AXMenuBarChild]? {
        guard elements.count <= childLimit else { return nil }
        var children: [AXMenuBarChild] = []
        for element in elements {
            guard now() < deadline else { return nil }
            children.append(child(element))
        }
        return now() < deadline ? children : nil
    }

    private static func bar(holding hit: AXUIElement, messagingTimeout: Float, until deadline: ContinuousClock.Instant) -> AXUIElement? {
        guard ContinuousClock.now < deadline else { return nil }
        AXUIElementSetMessagingTimeout(hit, messagingTimeout)
        switch AXPrimitives.stringAttribute(hit, kAXRoleAttribute) {
        case kAXMenuBarRole: return hit
        case kAXMenuBarItemRole:
            guard ContinuousClock.now < deadline,
                  let parent = AXPrimitives.elementAttribute(hit, kAXParentAttribute),
                  ContinuousClock.now < deadline
            else { return nil }
            AXUIElementSetMessagingTimeout(parent, messagingTimeout)
            return AXPrimitives.stringAttribute(parent, kAXRoleAttribute) == kAXMenuBarRole ? parent : nil
        default: return nil
        }
    }

    private static func child(of element: AXUIElement, messagingTimeout: Float, until deadline: ContinuousClock.Instant) -> AXMenuBarChild {
        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        let values = AXElement(element).values([kAXRoleAttribute, kAXEnabledAttribute, "AXFrame"])
        var child = AXMenuBarChild(
            role: values[kAXRoleAttribute] as? String,
            frame: nil,
            isEnabled: values[kAXEnabledAttribute] as? Bool ?? false
        )
        if child.isTitle {
            child.frame = values["AXFrame"] as? CGRect ?? (ContinuousClock.now < deadline ? AXPrimitives.frame(of: element) : nil)
        }
        return child
    }
}
