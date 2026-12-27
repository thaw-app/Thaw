//
//  DeviceBatteryReader.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import IOKit.ps
import notify

/// The accessories' batteries as macOS already keeps them for its own battery list, which takes no Bluetooth permission.
/// The call and the announcements are not public API, so a macOS update can remove them; there are no devices then.
enum DeviceBatteryReader {
    static let announcements = ["attach", "source", "timeremaining"].map { "com.apple.system.accpowersources.\($0)" }

    private static let accessories: Int32 = 4
    private static let copySources: (@Sendable @convention(c) (Int32) -> Unmanaged<CFTypeRef>?)? = {
        let everyImage = UnsafeMutableRawPointer(bitPattern: -2)
        guard let symbol = dlsym(everyImage, "IOPSCopyPowerSourcesByType") else { return nil }
        return unsafeBitCast(symbol, to: (@Sendable @convention(c) (Int32) -> Unmanaged<CFTypeRef>?).self)
    }()

    static func devices() -> [DeviceBattery] {
        guard let info = copySources?(accessories)?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return [] }
        return DeviceBattery.devices(sources.compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] })
    }
}

/// What the system announces by name, for as long as someone listens.
enum SystemAnnouncements {
    private static let queue = DispatchQueue(label: "org.thaw.cards.announcements", qos: .utility)

    static func stream(_ names: [String]) -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let tokens = names.compactMap { name -> Int32? in
                var token: Int32 = 0
                let status = notify_register_dispatch(name, &token, queue) { _ in continuation.yield() }
                return status == UInt32(NOTIFY_STATUS_OK) ? token : nil
            }
            continuation.onTermination = { _ in tokens.forEach { notify_cancel($0) } }
        }
    }
}

extension AsyncStream where Element: Sendable {
    /// The same moments without the values.
    func signals() -> AsyncStream<Void> {
        AsyncStream<Void>(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let relay = Task {
                for await _ in self {
                    continuation.yield()
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in relay.cancel() }
        }
    }
}
