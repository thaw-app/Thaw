//
//  NetworkReader.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Darwin
import Foundation

/// Bytes an interface has moved since it came up.
struct NetworkCounter: Equatable {
    var received: UInt64
    var sent: UInt64
}

/// Turns counters into speeds.
struct NetworkMeter {
    private var previous: (counters: [String: NetworkCounter], time: ContinuousClock.Instant)?

    mutating func restart() {
        previous = nil
    }

    /// Measured per interface, as one that has just appeared brings a total from before it was watched.
    mutating func sample(_ counters: [String: NetworkCounter], now: ContinuousClock.Instant) -> CardSample? {
        defer { previous = (counters, now) }
        guard let previous, now > previous.time else { return nil }
        let seconds = (now - previous.time) / .seconds(1)
        var received: UInt64 = 0
        var sent: UInt64 = 0
        for (name, counter) in counters {
            guard let before = previous.counters[name], counter.received >= before.received, counter.sent >= before.sent else { continue }
            received += counter.received - before.received
            sent += counter.sent - before.sent
        }
        return .network(down: Double(received) / seconds, up: Double(sent) / seconds)
    }
}

enum NetworkReader {
    static func section(address: String?) -> CardMenuSection? {
        address.map { CardMenuSection(title: "Local IP address", items: [CardMenuItem(title: "Copy \($0)", action: .copy($0))]) }
    }

    /// The address of the connection the Mac prefers.
    static func localAddress() -> String? {
        let addresses = addresses()
        return NetworkWatcher.shared.interfaces.lazy.compactMap { addresses[$0] }.first
    }

    /// The first IPv4 address of each interface.
    static func addresses() -> [String: String] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return [:] }
        defer { freeifaddrs(list) }
        var addresses: [String: String] = [:]
        for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let entry = entry?.pointee, let address = entry.ifa_addr, Int32(address.pointee.sa_family) == AF_INET else { continue }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let name = String(cString: entry.ifa_name)
            addresses[name] = addresses[name] ?? String(bytes: text.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), encoding: .utf8)
        }
        return addresses
    }

    /// Only the Mac's own connections. A VPN's traffic passes through one of them and would count twice.
    static func counters() -> [String: NetworkCounter] {
        var query = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&query, UInt32(query.count), nil, &size, nil, 0) == 0 else { return [:] }
        // Room for an interface that appears between the two calls.
        size += 4096
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&query, UInt32(query.count), &buffer, &size, nil, 0) == 0 else { return [:] }
        var counters: [String: NetworkCounter] = [:]
        buffer.withUnsafeBytes { bytes in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= size {
                let header = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { return }
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= size {
                    let info = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    if let name = name(in: bytes[offset ..< min(offset + Int(header.ifm_msglen), size)]), name.hasPrefix("en") || name.hasPrefix("pdp_ip") {
                        counters[name] = NetworkCounter(received: info.ifm_data.ifi_ibytes, sent: info.ifm_data.ifi_obytes)
                    }
                }
                offset += Int(header.ifm_msglen)
            }
        }
        return counters
    }

    /// The name follows the counters. Asking the system for it lists every interface again each time.
    private static func name(in message: Slice<UnsafeRawBufferPointer>) -> String? {
        let address = message.dropFirst(MemoryLayout<if_msghdr2>.size)
        guard let lengthOffset = MemoryLayout<sockaddr_dl>.offset(of: \.sdl_nlen),
              let nameOffset = MemoryLayout<sockaddr_dl>.offset(of: \.sdl_data),
              address.count > nameOffset
        else { return nil }
        return String(bytes: address.dropFirst(nameOffset).prefix(Int(address[address.startIndex + lengthOffset])), encoding: .utf8)
    }
}
