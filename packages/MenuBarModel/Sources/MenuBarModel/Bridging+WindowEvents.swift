//
//  Bridging+WindowEvents.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Synchronization

/// A window change the window server reports, without saying whose window it is or what changed.
public enum WindowServerWindowEvent: Sendable, Equatable {
    /// Some app made a window. Its later changes arrive only once it is followed.
    case created
    /// A followed window moved, changed size, came on screen, left it or closed.
    case changed

    /// The event ids, found by testing on macOS 27.4, that Thaw listens for.
    static let createdEventID: UInt32 = 1325
    /// In order: closed, moved, resized, ordered in, ordered out.
    static let changedEventIDs: [UInt32] = [804, 806, 807, 815, 816]

    /// The event a window server notification id stands for, or nil for one Thaw doesn't use.
    init?(eventID: UInt32) {
        if eventID == Self.createdEventID {
            self = .created
        } else if Self.changedEventIDs.contains(eventID) {
            self = .changed
        } else {
            return nil
        }
    }
}

public extension Bridging {
    /// Sends window events to handler, which replaces any earlier one; nil drops them.
    ///
    /// The callbacks are registered once per process and cannot be removed.
    /// Called on whichever thread receives the window server's message.
    /// - Returns: False when a symbol is missing or a registration failed, so some changes go unreported.
    @discardableResult
    static func setWindowEventHandler(_ handler: (@Sendable (WindowServerWindowEvent) -> Void)?) -> Bool {
        storeWindowEventHandler(handler)
        guard handler != nil else { return true }
        return windowEventRegistration.withLock { registered in
            if let registered {
                return registered
            }
            let result = registerWindowEvents()
            registered = result
            return result
        }
    }

    /// Asks for the changes of these windows, whichever apps own them, in place of the ones asked for before.
    /// An empty list ends them.
    static func followWindowEvents(of windowIDs: [CGWindowID]) {
        // The window server reads the list's address even when it is empty.
        let list = windowIDs.isEmpty ? [kCGNullWindowID] : windowIDs
        let status = SLSWindowNotifications.request?(cgsMainConnectionID(), list, Int32(windowIDs.count))
        if let status, status != .success {
            windowEventLog.warning("Following \(windowIDs.count) windows failed with error \(status.logString)")
        }
    }
}

extension Bridging {
    static func storeWindowEventHandler(_ handler: (@Sendable (WindowServerWindowEvent) -> Void)?) {
        windowEventHandler.withLock { $0 = handler.map(WindowEventHandlerBox.init(call:)) }
    }

    static func dispatchWindowEvent(eventID: UInt32) {
        guard let event = WindowServerWindowEvent(eventID: eventID) else { return }
        let handler = windowEventHandler.withLock { $0 }
        handler?.call(event)
    }
}

private extension Bridging {
    /// Wrapped for the same reason as the Space event handler: a bare closure in a Mutex nests thunks per event.
    struct WindowEventHandlerBox: Sendable {
        let call: @Sendable (WindowServerWindowEvent) -> Void
    }

    static let windowEventHandler = Mutex<WindowEventHandlerBox?>(nil)
    static let windowEventRegistration = Mutex<Bool?>(nil)
    static let windowEventLog = DiagLog(category: "WindowEvents")

    static func registerWindowEvents() -> Bool {
        guard
            let register = SLSConnectionNotifications.register,
            let registerForAll = SLSWindowNotifications.registerForAll,
            SLSWindowNotifications.request != nil
        else {
            windowEventLog.warning("Window server window events are missing on this macOS")
            return false
        }
        let connection = cgsMainConnectionID()
        // The creation of other apps' windows is announced only to this kind of registration.
        var statuses = [registerForAll({ eventID, _, _, _ in Bridging.dispatchWindowEvent(eventID: eventID) }, WindowServerWindowEvent.createdEventID, nil)]
        for eventID in WindowServerWindowEvent.changedEventIDs {
            statuses.append(register(connection, { eventID, _, _, _, _ in Bridging.dispatchWindowEvent(eventID: eventID) }, eventID, nil))
        }
        let failures = statuses.filter { $0 != .success }
        if let failure = failures.first {
            windowEventLog.warning("Registering for \(failures.count) window events failed, the first with error \(failure.logString)")
        }
        return failures.isEmpty
    }
}
