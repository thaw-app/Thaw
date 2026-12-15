//
//  SimpleSemaphoreTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

@testable import MenuBarModel
import Testing

@Suite("Simple semaphore")
struct SimpleSemaphoreTests {
    @Test("A timed wait cancelled as its permit arrives gives the permit back")
    func cancelledAsThePermitArrives() async throws {
        let semaphore = SimpleSemaphore(value: 1)
        for _ in 0 ..< 200 {
            try await semaphore.wait(timeout: .seconds(2))
            let waiter = Task { try await semaphore.wait(timeout: .seconds(30)) }
            try await Task.sleep(for: .milliseconds(2))
            waiter.cancel()
            await semaphore.signal()
            if await (try? waiter.value) != nil {
                await semaphore.signal()
            }
        }
        try await semaphore.wait(timeout: .seconds(2))
    }
}
