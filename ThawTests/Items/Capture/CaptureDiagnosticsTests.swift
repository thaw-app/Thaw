//
//  CaptureDiagnosticsTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Foundation
import ImageIO
import MenuBarModel
import Testing
@testable import Thaw

/// Sampled crops land in a folder the test owns; the budgets are process-wide, so each test uses its own owner PID.
@Suite("Capture diagnostics save sampled crops")
struct CaptureDiagnosticsRecordingTests {
    private let directory = FileManager.default.temporaryDirectory
        .appending(path: ScratchDefaults.name("CaptureDiagnosticsRecordingTests"), directoryHint: .isDirectory)

    private static func item(ownerPID: pid_t) -> MenuBarItem {
        ItemsFixture.item("Item", bundle: "com.example.diagnostics", x: 800, width: 22, windowID: 7778, ownerPID: ownerPID, sourcePID: ownerPID)
    }

    private static func image(width: Int, height: Int) -> CGImage {
        try! ItemsFixture.image(width: width, height: height, color: CGColor(red: 0, green: 0, blue: 1, alpha: 1))
    }

    private func savedImages(prefix: String) throws -> [CGImage] {
        guard FileManager.default.fileExists(atPath: directory.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix(prefix) }
            .compactMap { url in
                CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
            }
    }

    @Test("A cleaned crop is saved as a PNG of its own size, three per item at most")
    func cleanedCropIsSaved() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let item = Self.item(ownerPID: 999_801)
        for _ in 0 ..< 4 {
            CaptureDiagnostics.recordCleaned(Self.image(width: 18, height: 12), item: item, source: "test", isEnabled: true, directory: directory)
        }
        let saved = try savedImages(prefix: "cleaned-")
        #expect(saved.count == 3)
        #expect(saved.allSatisfy { $0.width == 18 && $0.height == 12 })
    }

    @Test("A raw crop is saved under its own name")
    func rawCropIsSaved() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        CaptureDiagnostics.record(
            Self.image(width: 10, height: 8), item: Self.item(ownerPID: 999_802),
            bounds: CGRect(x: 0, y: 0, width: 10, height: 8), source: "test", isEnabled: true, directory: directory
        )
        let saved = try savedImages(prefix: "crop-")
        #expect(saved.map(\.width) == [10])
        #expect(try savedImages(prefix: "cleaned-").isEmpty)
    }

    @Test("The picture kept for an item is saved once per item and replaced when it changes, whatever earlier crops used up")
    func storedPictureIsKeptPerItem() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = Self.item(ownerPID: 999_811)
        let second = Self.item(ownerPID: 999_812)
        // The three early attempts that fill an item's sample slots, as blank crops of a still-hidden item do.
        for _ in 0 ..< 3 {
            CaptureDiagnostics.record(Self.image(width: 18, height: 12), item: first, bounds: .zero, source: "test", isEnabled: true, directory: directory)
        }

        CaptureDiagnostics.recordStored(Self.image(width: 20, height: 12), item: first, isEnabled: true, directory: directory)
        CaptureDiagnostics.recordStored(Self.image(width: 24, height: 12), item: first, isEnabled: true, directory: directory)
        CaptureDiagnostics.recordStored(Self.image(width: 30, height: 12), item: second, isEnabled: true, directory: directory)

        let stored = try savedImages(prefix: "stored-")
        // One file per item, holding the latest picture.
        #expect(stored.map(\.width).sorted() == [24, 30])

        CaptureDiagnostics.recordStored(Self.image(width: 40, height: 12), item: second, isEnabled: false, directory: directory)
        #expect(try savedImages(prefix: "stored-").map(\.width).sorted() == [24, 30])
    }

    @Test("A picture kept unchanged is saved for an item that has no file yet, and never replaces one")
    func unchangedPictureFillsOnlyAMissingFile() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let item = Self.item(ownerPID: 999_813)

        CaptureDiagnostics.recordStored(Self.image(width: 20, height: 12), item: item, replacing: false, isEnabled: true, directory: directory)
        CaptureDiagnostics.recordStored(Self.image(width: 24, height: 12), item: item, replacing: false, isEnabled: true, directory: directory)

        #expect(try savedImages(prefix: "stored-").map(\.width) == [20])
    }

    @Test("Nothing is saved with diagnostics off or for an image larger than a menu bar item")
    func skippedCrops() {
        defer { try? FileManager.default.removeItem(at: directory) }
        let item = Self.item(ownerPID: 999_803)
        CaptureDiagnostics.recordCleaned(Self.image(width: 10, height: 8), item: item, source: "test", isEnabled: false, directory: directory)
        CaptureDiagnostics.recordCleaned(Self.image(width: 513, height: 8), item: item, source: "test", isEnabled: true, directory: directory)
        CaptureDiagnostics.recordCleaned(Self.image(width: 10, height: 129), item: item, source: "test", isEnabled: true, directory: directory)
        let bounds = CGRect(x: 0, y: 0, width: 10, height: 8)
        CaptureDiagnostics.record(Self.image(width: 10, height: 8), item: item, bounds: bounds, source: "test", isEnabled: false, directory: directory)
        CaptureDiagnostics.record(Self.image(width: 600, height: 8), item: item, bounds: bounds, source: "test", isEnabled: true, directory: directory)
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test("A folder that cannot be made saves nothing and does not throw")
    func uncreatableFolder() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let blocker = directory.appending(path: "blocker", directoryHint: .notDirectory)
        try Data("x".utf8).write(to: blocker)
        let item = Self.item(ownerPID: 999_804)
        let target = blocker.appending(path: "samples", directoryHint: .isDirectory)
        CaptureDiagnostics.recordCleaned(Self.image(width: 10, height: 8), item: item, source: "test", isEnabled: true, directory: target)
        CaptureDiagnostics.record(
            Self.image(width: 10, height: 8), item: item, bounds: .zero, source: "test", isEnabled: true, directory: target
        )
        #expect(!FileManager.default.fileExists(atPath: target.path))
    }

    @Test("Frame comparisons are off with diagnostics off and limited to three per item")
    func frameComparisonBudget() {
        #expect(!CaptureDiagnostics.shouldCompareFrame(ownerPID: 999_805, identity: "frame", isEnabled: false))
        let answers = (0 ..< 4).map { _ in
            CaptureDiagnostics.shouldCompareFrame(ownerPID: 999_805, identity: "frame", isEnabled: true)
        }
        #expect(answers == [true, true, true, false])
    }

    @Test("Samples go to a folder named for this process")
    func sampleDirectoryIsPerProcess() {
        let directory = CaptureDiagnostics.sampleDirectory
        #expect(directory.lastPathComponent == "ThawCaptureDiagnostics-\(ProcessInfo.processInfo.processIdentifier)")
        #expect(directory.deletingLastPathComponent().standardizedFileURL == FileManager.default.temporaryDirectory.standardizedFileURL)
    }
}

/// Settings › Tools enables Show Samples when it hears that a sample was written.
@MainActor
@Suite("Capture sample notice")
struct CaptureDiagnosticsSampleTests {
    private let directory = FileManager.default.temporaryDirectory
        .appending(path: "CaptureDiagnosticsSampleTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    @Test("Writing a raw or cleaned sample posts the notice, and a disabled log posts none")
    func writingASamplePostsTheNotice() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let image = try ItemsFixture.image(width: 8, height: 8, color: CGColor(red: 0, green: 0, blue: 1, alpha: 1))
        let item = LayoutEditorWorld.item("Sample \(UUID().uuidString)")

        await confirmation("a notice per written sample", expectedCount: 2) { written in
            let observer = NotificationCenter.default.addObserver(forName: CaptureDiagnostics.didWriteSample, object: nil, queue: nil) { [directory] notice in
                // Other tests write samples at the same time.
                guard notice.object as? URL == directory else { return }
                written()
            }
            defer { NotificationCenter.default.removeObserver(observer) }

            CaptureDiagnostics.record(image, item: item, bounds: .zero, source: "test", isEnabled: false, directory: directory)
            CaptureDiagnostics.record(image, item: item, bounds: .zero, source: "test", isEnabled: true, directory: directory)
            CaptureDiagnostics.recordCleaned(image, item: item, source: "test", isEnabled: true, directory: directory)
        }
    }
}

@Suite("Capture diagnostic sampling budget")
struct CaptureDiagnosticSamplingTests {
    @Test("A repeated item cannot exhaust the other items' budget")
    func repeatedItemCannotExhaustOtherItemsBudget() {
        var budget = CaptureDiagnostics.SamplingBudget()
        #expect(budget.reserve(for: "owner-a:item") == 1)
        #expect(budget.reserve(for: "owner-a:item") == 2)
        #expect(budget.reserve(for: "owner-a:item") == 3)
        #expect(budget.reserve(for: "owner-a:item") == nil)
        #expect(budget.reserve(for: "owner-b:item") == 4)
    }

    @Test("Changing item identities cannot produce unlimited samples")
    func changingItemIdentitiesCannotProduceUnlimitedSamples() {
        var budget = CaptureDiagnostics.SamplingBudget()
        for index in 1 ... 96 {
            #expect(budget.reserve(for: "item-\(index)") == index)
        }
        #expect(budget.reserve(for: "another-item") == nil)
        #expect(budget.reserve(for: "item-1") == nil)
    }
}
