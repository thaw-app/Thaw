//
//  main.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import Thwidgets

/// Draws the window row and the menu bar items to a picture without opening a window.
@MainActor
func shoot(to path: String) async throws {
    let file = FileManager.default.temporaryDirectory.appending(path: "CardShot-\(getpid()).json")
    defer { try? FileManager.default.removeItem(at: file) }
    let store = CardSettingsStore(file: file)
    for card in Card.allCases { _ = try? store.place(card, .both) }
    let engine = CardEngine(surface: .window, store: store)
    engine.isMounted = true
    engine.isPresented = true
    try? await Task.sleep(for: .seconds(20))
    let view = HStack(spacing: 0) {
        ForEach([ColorScheme.light, .dark], id: \.self) { scheme in
            VStack(spacing: 24) {
                CardGrid(engine: engine).frame(width: 726)
                HStack(spacing: 16) {
                    ForEach(engine.models) { Image(nsImage: BarContent($0.card, $0.content).image()).renderingMode(.template) }
                    Image(nsImage: BarContent(.battery, CardContent(.battery(level: 0.62, isCharging: false), after: nil)).image()).renderingMode(.template)
                    Image(nsImage: BarContent(.dock, CardContent(.dock(name: "Dock", monitors: 0, failing: "MSI"), after: nil)).image()).renderingMode(.template)
                }
                .foregroundStyle(.primary)
            }
            .padding(20)
            .background(scheme == .dark ? Color(white: 0.15) : Color(white: 0.96))
            .environment(\.colorScheme, scheme)
        }
    }
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    guard let tiff = renderer.nsImage?.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) else { return }
    try png.write(to: URL(filePath: path))
}

try await shoot(to: CommandLine.arguments[1])
