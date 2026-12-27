//
//  SoundOutput.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Synchronization

/// Where the Mac's sound goes and how loud it is.
public struct SoundOutput: Equatable, Sendable {
    public let name: String
    /// Nil for an output whose volume the Mac can't change, as with many monitors.
    public let volume: Double?
    public let isMuted: Bool

    public init(name: String, volume: Double?, isMuted: Bool) {
        self.name = name
        self.volume = volume
        self.isMuted = isMuted
    }

    /// The output now, then each change CoreAudio announces. Nil while the Mac has no output.
    public static func updates() -> AsyncStream<SoundOutput?> {
        AudioWatcher.shared.outputs()
    }
}

/// Hands each new value to everyone who listens, beginning with the last one.
final class Broadcast<Value: Equatable & Sendable>: Sendable {
    private struct State {
        var last: Value?
        var listeners: [UUID: AsyncStream<Value>.Continuation] = [:]
    }

    private let state = Mutex(State())

    var listenerCount: Int {
        state.withLock(\.listeners.count)
    }

    func stream() -> AsyncStream<Value> {
        let (stream, continuation) = AsyncStream.makeStream(of: Value.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        continuation.onTermination = { [weak self] _ in
            self?.state.withLock { _ = $0.listeners.removeValue(forKey: id) }
        }
        state.withLock { state in
            state.listeners[id] = continuation
            if let last = state.last {
                continuation.yield(last)
            }
        }
        return stream
    }

    func send(_ value: Value) {
        state.withLock { state in
            guard state.last != value else { return }
            state.last = value
            state.listeners.values.forEach { $0.yield(value) }
        }
    }
}
