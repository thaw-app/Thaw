//
//  AXSubprocessError.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation

public enum AXSubprocessError: Error, CustomStringConvertible {
    case helperUnavailable(String)
    case helperNotRunning
    case helperExited
    case unexpectedReply
    /// A newer request on a latest-wins lane replaced this one.
    case superseded

    public var description: String {
        switch self {
        case let .helperUnavailable(reason): "AX helper unavailable: \(reason)"
        case .helperNotRunning: "AX helper is not running"
        case .helperExited: "AX helper exited mid-request"
        case .unexpectedReply: "AX helper answered a different request"
        case .superseded: "AX helper request was superseded"
        }
    }
}
