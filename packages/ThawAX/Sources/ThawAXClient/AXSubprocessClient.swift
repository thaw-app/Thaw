//
//  AXSubprocessClient.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import Foundation
import Synchronization
import ThawAXCore

/// Talks to one AX helper process with any number of requests in flight.
///
/// Replies arrive out of order, one lane per kind of work, so a stuck walk
/// never delays a hit-test. A timeout fails one request; the process is
/// replaced only when it exits or keeps timing out.
public final class AXSubprocessClient: Sendable {
    public struct Configuration: Sendable {
        /// Absolute URL of the helper executable.
        public var helperURL: URL
        /// Seconds a request waits for its reply unless it says otherwise.
        public var replyTimeoutSeconds: Double

        public init(helperURL: URL, replyTimeoutSeconds: Double = 10) {
            self.helperURL = helperURL
            self.replyTimeoutSeconds = replyTimeoutSeconds
        }
    }

    private struct Pending {
        let continuation: CheckedContinuation<AXHelperReply, Error>
        let timer: Task<Void, Never>?
    }

    /// Timeouts in a row after which the helper counts as wedged and is
    /// replaced. A single slow request is not reason enough to fail the rest.
    private static let wedgedAfterTimeouts = 3

    /// Consecutive replyless exits after which the helper is abandoned for the
    /// session, so a security agent killing it does not see hundreds of
    /// respawns. Callers fall back to in-process reads.
    private static let abandonAfterExits = 5

    private struct State {
        var process: Process?
        var input: FileHandle?
        var generation: UInt64 = 0
        var nextID: UInt64 = 0
        var pending: [UInt64: Pending] = [:]
        /// Ids cancelled before their continuation was registered.
        var cancelledEarly: Set<UInt64> = []
        var consecutiveTimeouts = 0
        var consecutiveExits = 0
        var isAbandoned = false
        var lastExit: String?
        /// The tail of the running helper's stderr. A helper that dies before it
        /// can reply, in dyld for instance, says why only there.
        var helperStandardError = Data()
    }

    private static let standardErrorTailLength = 2048

    private let configuration: Configuration
    private let state = Mutex(State())

    /// Serializes frame writes; frames must not interleave on the pipe.
    private let writeLock = NSLock()

    public init(configuration: Configuration) {
        self.configuration = configuration
    }

    /// How the most recent helper ended, for the caller's log: its exit
    /// status or the signal that killed it, or that its reply could not be
    /// read. Nil until a helper has ended unexpectedly.
    public var lastExitDescription: String? {
        state.withLock { $0.lastExit }
    }

    /// Whether the client has stopped launching the helper for this session
    /// after it kept exiting. See abandonAfterExits.
    public var hasAbandonedHelper: Bool {
        state.withLock { $0.isAbandoned }
    }

    deinit {
        stop()
    }

    /// Enumerates through the helper, launching it if needed.
    public func enumerate(_ request: AXEnumerateRequest = AXEnumerateRequest()) async throws -> AXEnumerateReply {
        guard case let .enumerate(reply) = try await send(.enumerate(request)) else {
            throw AXSubprocessError.unexpectedReply
        }
        return reply
    }

    /// Sends request and waits for its reply, launching the helper if
    /// needed. A helper that exits mid-request is replaced and the request
    /// sent once more, except a press: it may already have happened.
    public func send(_ request: AXHelperRequest, timeoutSeconds: Double? = nil) async throws -> AXHelperReply {
        let timeout = timeoutSeconds ?? configuration.replyTimeoutSeconds
        do {
            return try await sendOnce(request, timeoutSeconds: timeout)
        } catch AXSubprocessError.helperExited where request.lane != .press {
            return try await sendOnce(request, timeoutSeconds: timeout)
        }
    }

    private func sendOnce(_ request: AXHelperRequest, timeoutSeconds: Double) async throws -> AXHelperReply {
        let id = state.withLock { state in
            state.nextID &+= 1
            return state.nextID
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                register(id: id, request: request, timeoutSeconds: timeoutSeconds, continuation: continuation)
            }
        } onCancel: {
            self.finish(id, with: .failure(CancellationError()), cancelledEarlyIfAbsent: true)
        }
    }

    private func register(
        id: UInt64,
        request: AXHelperRequest,
        timeoutSeconds: Double,
        continuation: CheckedContinuation<AXHelperReply, Error>
    ) {
        let input: FileHandle
        do {
            input = try state.withLock { state throws -> FileHandle in
                if state.cancelledEarly.remove(id) != nil {
                    throw CancellationError()
                }
                let input = try ensureStarted(&state)
                let timer = Task { [weak self] in
                    do {
                        try await Task.sleep(for: .seconds(timeoutSeconds))
                    } catch {
                        return
                    }
                    self?.timedOut(id)
                }
                state.pending[id] = Pending(continuation: continuation, timer: timer)
                return input
            }
        } catch {
            continuation.resume(throwing: error)
            return
        }

        do {
            try writeLock.withLock {
                try AXWire.write(AXRequestFrame(id: id, request: request), to: input)
            }
        } catch {
            // The pipe is gone, so the helper is too. The reader sees the same
            // end of stream and fails everything else in flight.
            finish(id, with: .failure(AXSubprocessError.helperExited))
        }
    }

    // MARK: - Completion

    private func finish(
        _ id: UInt64,
        with result: Result<AXHelperReply, Error>,
        cancelledEarlyIfAbsent: Bool = false
    ) {
        let entry = state.withLock { state -> Pending? in
            let entry = state.pending.removeValue(forKey: id)
            if entry == nil, cancelledEarlyIfAbsent {
                state.cancelledEarly.insert(id)
            }
            return entry
        }
        guard let entry else { return }
        entry.timer?.cancel()
        entry.continuation.resume(with: result)
    }

    private func timedOut(_ id: UInt64) {
        let isWedged = state.withLock { state -> Bool in
            guard state.pending[id] != nil else { return false }
            state.consecutiveTimeouts += 1
            guard state.consecutiveTimeouts >= Self.wedgedAfterTimeouts else { return false }
            // The replacement starts its own run; otherwise each timeout it
            // sees counts as the fourth in a row and replaces it again.
            state.consecutiveTimeouts = 0
            return true
        }
        finish(id, with: .failure(AXWire.WireError.timedOut))
        if isWedged {
            restart()
        }
    }

    /// Routes one reply frame to whoever is waiting for it.
    private func deliver(_ frame: AXReplyFrame) {
        state.withLock { state in
            state.consecutiveTimeouts = 0
            state.consecutiveExits = 0
        }
        switch frame.outcome {
        case let .reply(reply):
            finish(frame.id, with: .success(reply))
        case .superseded:
            finish(frame.id, with: .failure(AXSubprocessError.superseded))
        }
    }

    // MARK: - Process lifecycle

    /// Stops the helper by closing its stdin; it exits on EOF. Every request in
    /// flight fails. Safe to call more than once.
    public func stop() {
        restart()
    }

    private func restart() {
        let failed = state.withLock { state -> [Pending] in
            Self.tearDown(&state)
            let failed = Array(state.pending.values)
            state.pending.removeAll()
            return failed
        }
        for entry in failed {
            entry.timer?.cancel()
            entry.continuation.resume(throwing: AXSubprocessError.helperExited)
        }
    }

    /// Whether a helper executable exists at the given location.
    public static func helperIsAvailable(at url: URL) -> Bool {
        FileManager.default.isExecutableFile(atPath: url.path)
    }

    /// The helper location inside a packaged app, or nil when it is absent.
    public static func embeddedHelperURL(in appBundle: Bundle = .main) -> URL? {
        let candidates = [
            appBundle.bundleURL.appendingPathComponent("Contents/Helpers/ThawAXHelper"),
            appBundle.bundleURL.appendingPathComponent("Contents/MacOS/ThawAXHelper"),
        ]
        return candidates.first { helperIsAvailable(at: $0) }
    }
}

extension AXSubprocessClient {
    /// Returns the running helper's input, launching it if needed.
    private func ensureStarted(_ state: inout State) throws -> FileHandle {
        if let process = state.process, process.isRunning, let input = state.input {
            return input
        }
        Self.tearDown(&state)

        guard !state.isAbandoned else {
            throw AXSubprocessError.helperUnavailable("stopped after \(Self.abandonAfterExits) exits in a row")
        }

        guard Self.helperIsAvailable(at: configuration.helperURL) else {
            throw AXSubprocessError.helperUnavailable(configuration.helperURL.path)
        }

        let process = Process()
        process.executableURL = configuration.helperURL
        let inputPipe = Pipe()
        let outputPipe = Pipe()
        process.standardInput = inputPipe
        process.standardOutput = outputPipe
        let errorPipe = Pipe()
        process.standardError = errorPipe
        state.helperStandardError.removeAll()
        captureStandardError(from: errorPipe)

        do {
            try process.run()
        } catch {
            throw AXSubprocessError.helperUnavailable(String(describing: error))
        }

        // A helper that dies between requests closes the pipe under the next
        // write; without this that write raises SIGPIPE and kills Thaw instead
        // of throwing, so the request never gets to fail over.
        _ = fcntl(inputPipe.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)

        state.generation &+= 1
        let readerGeneration = state.generation
        let output = outputPipe.fileHandleForReading
        let reader = Thread { [weak self] in
            self?.readReplies(from: output, process: process, generation: readerGeneration)
        }
        reader.name = "ThawAXClient.reader"
        reader.qualityOfService = .userInteractive
        reader.start()

        state.process = process
        state.input = inputPipe.fileHandleForWriting
        return inputPipe.fileHandleForWriting
    }

    /// Mirrors the helper's standard error to ours and keeps its tail for the
    /// exit report.
    private func captureStandardError(from errorPipe: Pipe) {
        errorPipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                return
            }
            FileHandle.standardError.write(data)
            guard let self else { return }
            self.state.withLock { state in
                state.helperStandardError.append(data)
                if state.helperStandardError.count > Self.standardErrorTailLength {
                    state.helperStandardError.removeFirst(state.helperStandardError.count - Self.standardErrorTailLength)
                }
            }
        }
    }

    /// The captured tail as text. Skips the continuation bytes a cut leaves at
    /// the start. The decode is lossy on purpose: a byte that still isn't UTF-8
    /// becomes U+FFFD and the text around it stays as written, where a failable
    /// decode would lose the whole message.
    static func standardErrorText(_ tail: Data) -> String {
        let start = tail.drop { $0 & 0b1100_0000 == 0b1000_0000 }
        // swiftlint:disable:next optional_data_string_conversion
        return String(decoding: start, as: UTF8.self)
    }

    /// Reads reply frames until the helper's output ends, then fails whatever
    /// was still waiting on that process.
    private func readReplies(from output: FileHandle, process: Process, generation readerGeneration: UInt64) {
        var unreadableReply: Error?
        // A plain thread never drains autorelease pools, so each read gets
        // its own, or every frame's buffers live forever.
        while autoreleasepool(invoking: {
            let frame: AXReplyFrame?
            do {
                frame = try AXWire.read(AXReplyFrame.self, from: output)
            } catch {
                unreadableReply = error
                frame = nil
            }
            guard let frame else { return false }
            deliver(frame)
            return true
        }) {}
        try? output.close()
        // Only the process this reader served may take the state down; a
        // restart may already have launched its replacement.
        let isCurrent = state.withLock { $0.generation == readerGeneration }
        if isCurrent {
            noteUnexpectedEnd(of: process, unreadableReply: unreadableReply)
            restart()
        }
    }

    /// Records how a helper that was still meant to be serving ended, and
    /// gives up on it after too many in a row.
    private func noteUnexpectedEnd(of process: Process, unreadableReply: Error?) {
        // The pipe closes a moment before the process is reaped; wait briefly
        // so the status is the real one rather than "still running".
        let deadline = Date().addingTimeInterval(0.5)
        while process.isRunning, Date() < deadline {
            usleep(10000)
        }
        let reason = if let unreadableReply {
            "unreadable reply: \(unreadableReply)"
        } else if process.isRunning {
            "closed its output but kept running"
        } else if process.terminationReason == .uncaughtSignal {
            "killed by signal \(process.terminationStatus)"
        } else {
            "exited with status \(process.terminationStatus)"
        }
        state.withLock { state in
            let tail = Self.standardErrorText(state.helperStandardError)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "\n", with: " | ")
            let description = tail.isEmpty ? reason : "\(reason); stderr: \(tail)"
            state.lastExit = description
            state.consecutiveExits += 1
            if state.consecutiveExits >= Self.abandonAfterExits {
                state.isAbandoned = true
            }
        }
    }

    private static func tearDown(_ state: inout State) {
        try? state.input?.close()
        state.input = nil
        if let process = state.process, process.isRunning {
            process.terminate()
        }
        state.process = nil
        state.generation &+= 1
    }
}
