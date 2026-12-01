//
//  DDCChannel.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import IOKit

/// One external monitor's DDC/CI line on Apple silicon, through the private IOAVService calls.
/// Every exchange runs on one serial queue: monitors drop requests that overlap.
final class DDCChannel: @unchecked Sendable {
    private let service: CFTypeRef
    private static let queue = DispatchQueue(label: "ThawExtraHelper.DDC", qos: .userInitiated)

    /// Nil when the IOAVService calls are missing or the service has no channel.
    init?(service entry: io_service_t) {
        guard let calls = IOAVCalls.shared, let service = calls.create(nil, entry)?.takeRetainedValue() else {
            return nil
        }
        self.service = service
    }

    func read(_ code: VCPCode) async -> VCPReading? {
        await run { [self] in
            for _ in 0 ..< Self.attempts {
                guard send(DDCPacket.getRequest(code)) else { continue }
                // The monitor needs this long to prepare its answer.
                usleep(40000)
                var reply = [UInt8](repeating: 0, count: DDCPacket.replyLength)
                if IOAVCalls.shared?.read(service, UInt32(DDCPacket.address), 0, &reply, UInt32(reply.count)) == kIOReturnSuccess,
                   let reading = DDCPacket.reading(from: reply, for: code)
                {
                    return reading
                }
                usleep(20000)
            }
            return nil
        }
    }

    @discardableResult
    func write(_ code: VCPCode, value: UInt16) async -> Bool {
        await run { [self] in
            (0 ..< Self.attempts).contains { _ in send(DDCPacket.setRequest(code, value: value)) }
        }
    }

    private static let attempts = 3

    private func send(_ packet: [UInt8]) -> Bool {
        var packet = packet
        // Spaced out, since a monitor ignores a request that follows the last one too closely.
        usleep(10000)
        return IOAVCalls.shared?.write(service, UInt32(DDCPacket.address), UInt32(DDCPacket.hostAddress), &packet, UInt32(packet.count))
            == kIOReturnSuccess
    }

    private func run<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            Self.queue.async { continuation.resume(returning: work()) }
        }
    }
}

/// The IOAVService functions, looked up at run time since no SDK header declares them.
private struct IOAVCalls: @unchecked Sendable {
    typealias Create = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn

    let create: Create
    let read: Transfer
    let write: Transfer

    static let shared: IOAVCalls? = {
        let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
        guard let create = dlsym(handle, "IOAVServiceCreateWithService"),
              let read = dlsym(handle, "IOAVServiceReadI2C"),
              let write = dlsym(handle, "IOAVServiceWriteI2C")
        else {
            return nil
        }
        return IOAVCalls(
            create: unsafeBitCast(create, to: Create.self),
            read: unsafeBitCast(read, to: Transfer.self),
            write: unsafeBitCast(write, to: Transfer.self)
        )
    }()
}
