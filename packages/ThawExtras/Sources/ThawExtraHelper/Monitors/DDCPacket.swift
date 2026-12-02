//
//  DDCPacket.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

enum VCPCode: UInt8, Sendable {
    case speakerVolume = 0x62
    case audioMute = 0x8D

    /// The values VCP 0x8D takes; 0 is reserved.
    static let muted: UInt16 = 1
    static let unmuted: UInt16 = 2
}

/// A VCP feature's value and the most it can take.
struct VCPReading: Equatable, Sendable {
    var current: UInt16
    var maximum: UInt16
}

/// DDC/CI messages as the monitor's I2C channel carries them.
enum DDCPacket {
    /// The monitor's DDC/CI address, 0x6E written, 0x6F read.
    static let address: UInt8 = 0x37
    /// The host's address, which every request opens with.
    static let hostAddress: UInt8 = 0x51
    static let replyLength = 11

    static func getRequest(_ code: VCPCode) -> [UInt8] {
        framed([0x01, code.rawValue])
    }

    static func setRequest(_ code: VCPCode, value: UInt16) -> [UInt8] {
        framed([0x03, code.rawValue, UInt8(value >> 8), UInt8(value & 0xFF)])
    }

    /// The reading in a Get VCP Feature reply, or nil when the reply is damaged,
    /// answers another code, or says the monitor doesn't support the feature.
    static func reading(from reply: [UInt8], for code: VCPCode) -> VCPReading? {
        guard reply.count == replyLength,
              checksum(reply.dropLast(), seed: 0x50) == reply[replyLength - 1],
              reply[2] == 0x02, reply[3] == 0x00, reply[4] == code.rawValue
        else {
            return nil
        }
        return VCPReading(
            current: UInt16(reply[8]) << 8 | UInt16(reply[9]),
            maximum: UInt16(reply[6]) << 8 | UInt16(reply[7])
        )
    }

    /// The length byte has its high bit set; the checksum covers both addresses.
    private static func framed(_ payload: [UInt8]) -> [UInt8] {
        let body = [0x80 | UInt8(payload.count)] + payload
        return body + [checksum(body, seed: (address << 1) ^ hostAddress)]
    }

    private static func checksum(_ bytes: some Sequence<UInt8>, seed: UInt8) -> UInt8 {
        bytes.reduce(seed, ^)
    }
}
