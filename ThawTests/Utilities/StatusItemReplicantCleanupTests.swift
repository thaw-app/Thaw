//
//  StatusItemReplicantCleanupTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Testing
@testable import Thaw

@MainActor
@Suite("Status item replicant cleanup")
struct StatusItemReplicantCleanupTests {
    private let window = NSWindow()
    private let content = NSView()
    private weak var replicant: NSView?

    init() throws {
        StatusItemReplicantCleanup.install()
        let viewType = try #require(NSClassFromString("NSStatusItemReplicantView") as? NSView.Type)
        let view = viewType.init(frame: .zero)
        window.contentView = content
        content.addSubview(view)
        replicant = view
    }

    @Test("A detached replicant is released even when AppKit retains the content view")
    @available(macOS 26.0, *)
    func releasesDetachedReplicant() async {
        #expect(replicant?.window === window)
        window.contentView = nil
        await waitForCleanup()

        #expect(content.subviews.isEmpty)
        #expect(replicant == nil)
    }

    @Test("A replicant moving to another window stays attached")
    @available(macOS 26.0, *)
    func keepsReattachedReplicant() async {
        let destination = NSWindow()
        window.contentView = nil
        destination.contentView = content
        await waitForCleanup()

        #expect(replicant?.window === destination)
    }

    private func waitForCleanup() async {
        await withCheckedContinuation { continuation in
            DispatchQueue.main.async {
                continuation.resume()
            }
        }
    }
}
