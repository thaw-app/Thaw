//
//  Listener.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import XPC

/// XPC listener for offscreen SkyLight capture.
///
/// Explicitly nonisolated: XPC callbacks arrive on arbitrary threads, and the
/// target's default actor isolation is MainActor.
final nonisolated class Listener: @unchecked Sendable {
    private let diagLog = DiagLog(category: "CaptureListener")
    static let shared = Listener()

    private let name = MenuBarCaptureService.name
    private var xpcListener: XPCListener?
    private let captureLock = NSLock()
    private let instanceID = UInt64.random(in: .min ... .max)
    private var captureCount = 0

    private init() {
        // Intentionally empty: singleton state initializes at its declarations.
    }

    deinit {
        cancel()
    }

    private func handleMessage(_ message: XPCReceivedMessage) -> MenuBarCaptureService.Response? {
        do {
            return try handle(message.decode(as: MenuBarCaptureService.Request.self))
        } catch {
            diagLog.error("Capture listener failed to handle message with error \(error)")
            return nil
        }
    }

    private func handle(_ request: MenuBarCaptureService.Request) -> MenuBarCaptureService.Response? {
        switch request {
        case .start:
            return .start
        case let .configureLogging(filePath, rotationPolicy):
            if let rotationPolicy {
                // Prune by the app's retention policy, not this target's defaults.
                DiagnosticLogger.shared.setRotationPolicy(rotationPolicy)
            }
            guard let filePath else {
                // Diagnostic logging is off in the app; stop holding the
                // shared file open here too.
                DiagnosticLogger.shared.isEnabled = false
                return .configureLogging
            }
            let requested = URL(fileURLWithPath: filePath)
                .standardizedFileURL.resolvingSymlinksInPath()
            let approvedDir = DiagnosticLogger.shared.logDirectory
                .standardizedFileURL.resolvingSymlinksInPath()
            guard requested.path.hasPrefix(approvedDir.path + "/") else {
                diagLog.error(
                    "Capture listener rejected configureLogging path outside approved log directory: \(filePath)"
                )
                return nil
            }
            guard DiagnosticLogger.shared.attachToFile(at: requested) else {
                // Replying success would leave this process writing to the old
                // segment, which retention later deletes. Failing makes the app retry.
                diagLog.error(
                    "Capture listener failed to attach diagnostic logging to \(requested.path)"
                )
                return nil
            }
            return .configureLogging
        case let .captureBatch(batch):
            return capture(batch)
        case .recycle:
            scheduleExit()
            return .recycle
        }
    }

    private func capture(_ request: MenuBarCaptureService.CaptureBatchRequest) -> MenuBarCaptureService.Response {
        captureLock.lock()
        defer { captureLock.unlock() }

        let frames = autoreleasepool { () -> [MenuBarCaptureService.Frame] in
            captureFrames(request)
        }
        if MenuBarCaptureService.shouldRecycle(captureCount: captureCount) {
            scheduleExit()
        }
        return .captureBatch(
            MenuBarCaptureService.CaptureBatchResponse(
                requestID: request.requestID,
                instanceID: instanceID,
                frames: frames
            )
        )
    }

    private func captureFrames(
        _ request: MenuBarCaptureService.CaptureBatchRequest
    ) -> [MenuBarCaptureService.Frame] {
        let scale = CGFloat(request.expectedScale)
        guard scale > 0, scale.isFinite else { return [] }

        let allowed = Set(Bridging.getMenuBarWindowList(option: .itemsOnly))
        let windowIDs = MenuBarCaptureService.validatedWindowIDs(request.windowIDs, allowed: allowed)
        guard !windowIDs.isEmpty else { return [] }

        var storage = [CGWindowID: CGRect]()
        var orderedIDs = [CGWindowID]()
        var boundsUnion = CGRect.null
        for windowID in windowIDs {
            guard let bounds = Bridging.getWindowBounds(for: windowID) else { continue }
            guard Bridging.isValidCaptureBounds(bounds, scale: scale) else { continue }
            storage[windowID] = bounds
            orderedIDs.append(windowID)
            boundsUnion = boundsUnion.union(bounds)
        }
        guard !orderedIDs.isEmpty,
              Bridging.isValidCaptureBounds(boundsUnion, scale: scale)
        else {
            return []
        }

        let options = CGWindowImageOption(rawValue: request.optionRawValue)
        let composite = Bridging.captureWindowsImage(
            windowIDs: orderedIDs,
            options: options
        )
        guard let composite else {
            diagLog.debug("captureFrames: SkyLight returned nil for \(orderedIDs.count) windows")
            return []
        }
        captureCount += 1

        let expectedWidth = boundsUnion.width * scale
        guard abs(CGFloat(composite.width) - expectedWidth) < 1 else {
            diagLog.debug(
                "captureFrames: width mismatch (expected \(expectedWidth), got \(composite.width))"
            )
            return []
        }

        if let encoded = MenuBarCaptureService.encodeBGRA(composite),
           MenuBarCaptureService.isFullyTransparentBGRA(
               pixels: encoded.pixels,
               width: composite.width,
               height: composite.height,
               bytesPerRow: encoded.bytesPerRow
           )
        {
            return []
        }

        var frames = [MenuBarCaptureService.Frame]()
        var batchBytes = 0
        for windowID in orderedIDs {
            guard let bounds = storage[windowID] else { continue }
            let cropRect = CGRect(
                x: (bounds.origin.x - boundsUnion.origin.x) * scale,
                y: (bounds.origin.y - boundsUnion.origin.y) * scale,
                width: bounds.width * scale,
                height: bounds.height * scale
            )
            guard let cropped = composite.cropping(to: cropRect),
                  let encoded = MenuBarCaptureService.encodeBGRA(cropped)
            else {
                continue
            }
            batchBytes += encoded.pixels.count
            guard batchBytes <= 16 * 1024 * 1024 else { break }
            frames.append(
                MenuBarCaptureService.Frame(
                    windowID: windowID,
                    width: cropped.width,
                    height: cropped.height,
                    bytesPerRow: encoded.bytesPerRow,
                    scale: request.expectedScale,
                    pixels: encoded.pixels
                )
            )
        }
        return frames
    }

    private func scheduleExit() {
        DispatchQueue.main.async {
            exit(0)
        }
    }

    @available(macOS 26.0, *)
    private func uncheckedActivateWithSameTeamRequirement() throws {
        xpcListener = try XPCListener(service: name, requirement: .isFromSameTeam()) { request in
            request.accept { [self] message in
                self.handleMessage(message)
            }
        }
    }

    private func uncheckedActivateWithoutPeerRequirement() throws {
        xpcListener = try XPCListener(service: name) { request in
            request.accept { [self] message in
                self.handleMessage(message)
            }
        }
        diagLog.warning(
            "Capture listener is active WITHOUT peer validation: any local process may connect"
        )
    }

    /// Serves connections through the C XPC API, which has a peer requirement
    /// before macOS 26. Never returns.
    func runLegacyMain() -> Never {
        if !CodeSigningInfo.canRequireSameTeamPeer {
            diagLog.warning(
                "Capture listener is active WITHOUT peer validation: any local process may connect"
            )
        }
        xpc_main { connection in
            Listener.shared.acceptLegacy(connection)
        }
    }

    private func acceptLegacy(_ connection: xpc_connection_t) {
        guard LegacyXPCMessage.applySameTeamRequirement(
            to: connection,
            teamIdentifier: CodeSigningInfo.canRequireSameTeamPeer ? CodeSigningInfo.processTeamIdentifier : nil
        ) else {
            diagLog.error("Capture listener could not require a same-team peer; refusing the connection")
            LegacyXPCMessage.discard(connection)
            return
        }
        let sendable = SendableXPCObject(object: connection)
        xpc_connection_set_event_handler(connection) { [self] event in
            guard xpc_get_type(event) == XPC_TYPE_DICTIONARY else { return }
            handleLegacy(event, on: sendable.object)
        }
        xpc_connection_activate(connection)
    }

    private func handleLegacy(_ message: xpc_object_t, on connection: xpc_connection_t) {
        guard let reply = xpc_dictionary_create_reply(message) else { return }
        do {
            guard let data = LegacyXPCMessage.payload(in: message) else {
                diagLog.error("Capture listener got a message without a payload")
                xpc_connection_send_message(connection, reply)
                return
            }
            let request = try LegacyXPCMessage.decode(MenuBarCaptureService.Request.self, from: data)
            if let response = handle(request) {
                try LegacyXPCMessage.setPayload(response, in: reply)
            }
        } catch {
            diagLog.error("Capture listener failed to handle message with error \(error)")
        }
        // An empty reply tells the app the request failed.
        xpc_connection_send_message(connection, reply)
    }

    @available(macOS 26.0, *)
    func activate() {
        guard xpcListener == nil else {
            diagLog.notice("Capture listener is already active")
            return
        }
        do {
            if !CodeSigningInfo.canRequireSameTeamPeer {
                if CodeSigningInfo.codeSigningEnforcementIsOff {
                    diagLog.notice("Capture listener: code signing enforcement is off, activating without peer requirement")
                } else {
                    diagLog.notice("Capture listener: same-team peer requirement unavailable, activating without peer requirement")
                }
                try uncheckedActivateWithoutPeerRequirement()
            } else {
                try uncheckedActivateWithSameTeamRequirement()
            }
        } catch {
            diagLog.error("Failed to activate capture listener with error \(error)")
        }
    }

    func cancel() {
        xpcListener.take()?.cancel()
    }
}
