//
//  MenuBarCommandDragPause.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import AppKit
import ThawConcurrency

@MainActor
final class MenuBarCommandDragPause {
    struct Input {
        var isCommandDown = false
        var isButtonDown = false

        @MainActor static var current: Input {
            Input(isCommandDown: NSEvent.modifierFlags.contains(.command), isButtonDown: MouseHelpers.isButtonPressed())
        }
    }

    private let input: @MainActor () -> Input
    private let sleep: @MainActor (Duration) async throws -> Void
    private let press = TaskSlot()
    private var pressedInMenuBar = false

    init(input: @escaping @MainActor () -> Input, sleep: @escaping @MainActor (Duration) async throws -> Void) {
        self.input = input
        self.sleep = sleep
    }

    private var isActive: Bool {
        let input = input()
        return input.isCommandDown || (press.isRunning && input.isButtonDown)
    }

    func waitUntilReleased() async {
        while isActive, !Task.isCancelled {
            guard (try? await sleep(.milliseconds(50))) != nil else { return }
        }
    }

    func defersClick(
        inMenuBar: Bool, withCommand: Bool, untilReleased follow: @escaping @MainActor (_ inMenuBar: Bool) -> Void
    ) -> Bool {
        guard withCommand || isActive else { return false }
        pressedInMenuBar = pressedInMenuBar || inMenuBar
        guard !press.isRunning else { return true }
        press.replace { [weak self] ticket in
            await self?.waitUntilReleased()
            guard let self, press.isCurrent(ticket) else { return }
            let inMenuBar = pressedInMenuBar
            pressedInMenuBar = false
            follow(inMenuBar)
        }
        return true
    }

    func cancel() {
        press.cancel()
        pressedInMenuBar = false
    }
}
