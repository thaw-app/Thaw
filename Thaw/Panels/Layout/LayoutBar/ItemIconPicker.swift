//
//  ItemIconPicker.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import SwiftUI
import ThawUI
import UniformTypeIdentifiers

/// A window listing every small image an item's app ships, so the user picks
/// the one Thaw draws for the item when it has no capture. Works the same for
/// every app; an app that ships nothing still offers "Choose Image…".
@MainActor
enum ItemIconPicker {
    private static var window: NSWindow?

    static func present(for item: MenuBarItem, appState: AppState) {
        let bundleURL = item.sourcePID.flatMap { NSRunningApplication(processIdentifier: $0)?.bundleURL }
        let view = ItemIconPickerView(
            item: item,
            candidates: BundledStatusIcon.candidates(forBundleAt: bundleURL),
            onDone: { window?.close() }
        )
        .environment(appState)
        .thawTextSize()

        let panel = window ?? makeWindow()
        panel.title = String(localized: "Icon for \(MenuBarItemDisplayName.displayName(for: item))")
        panel.contentViewController = NSHostingController(rootView: view)
        panel.setContentSize(NSSize(width: 460, height: 420))
        panel.center()
        window = panel
        appState.activate(withPolicy: appState.userWindowActivationPolicy)
        panel.makeKeyAndOrderFront(nil)
    }

    private static func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 420),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 360, height: 280)
        return window
    }
}

/// Internal rather than private so tests can render the picker without opening its window.
struct ItemIconPickerView: View {
    let item: MenuBarItem
    let candidates: [BundledStatusIcon.Candidate]
    let onDone: () -> Void
    var library = IconLibrary.shared

    @State private var isImporting = false
    @State private var importError: LocalizedErrorWrapper?
    /// Optional, since the picker is also hosted without the app, in tests.
    @Environment(AppState.self) private var appState: AppState?

    private let columns = [GridItem(.adaptive(minimum: 56, maximum: 72), spacing: ThawSpacing.base)]

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.inset) {
            Text("Shown in place of \(Constants.displayName)'s picture of the item.")
                .font(ThawType.detail)
                .foregroundStyle(ThawInk.supporting)
                .fixedSize(horizontal: false, vertical: true)

            if candidates.isEmpty, !library.hasIcons {
                ThawEmptyState(
                    systemImage: "photo.on.rectangle",
                    title: "No icons found in this app",
                    caption: "Choose an image file instead."
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: ThawSpacing.gutter) {
                        if candidates.isEmpty {
                            Text("No icons found in this app")
                                .font(ThawType.detail)
                                .foregroundStyle(ThawInk.supporting)
                        } else {
                            candidateGrid
                        }
                        IconLibraryGrid(library: library) { choice in
                            if let image = Self.pickedImage(choice.data, isTemplate: choice.isTemplate) {
                                choose(image)
                            }
                        }
                    }
                    .padding(ThawSpacing.tight)
                }
            }

            HStack(spacing: ThawSpacing.base) {
                Button("Automatic") {
                    choose(nil)
                }
                .buttonStyle(.settingsGlass)
                .disabled(!MenuBarItemIconChoices.shared.hasChoice(for: item))
                .help("Use the app's own menu bar icon when \(Constants.displayName) finds one, and the app icon otherwise")
                Button("Choose Image…") {
                    isImporting = true
                }
                .buttonStyle(.settingsGlass)
                Spacer()
                Button("Done", action: onDone)
                    .buttonStyle(.thawProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(ThawSpacing.gutter)
        .refreshesIconLibrary(library)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.image]) { result in
            do {
                guard let image = try Self.pickedImage(result.get().contentsOfPickedFile()) else { return }
                choose(image)
            } catch {
                importError = LocalizedErrorWrapper(error)
            }
        }
        .errorAlert($importError)
    }

    private var candidateGrid: some View {
        LazyVGrid(columns: columns, spacing: ThawSpacing.base) {
            ForEach(candidates) { candidate in
                Button {
                    choose(candidate.image)
                } label: {
                    tile(candidate.image)
                }
                .buttonStyle(.plain)
                .thawRowHover(in: Self.tileShape)
                .help(candidate.name)
                .accessibilityLabel(candidate.name)
            }
        }
    }

    /// A picked file or library icon at menu bar size. A library icon brings its template flag;
    /// a picked file keeps the one NSImage gives it.
    static func pickedImage(_ data: Data, isTemplate: Bool? = nil) -> NSImage? {
        guard let image = NSImage(data: data) else { return nil }
        image.size = menuBarSize(for: image.size)
        if let isTemplate {
            image.isTemplate = isTemplate
        }
        return image
    }

    private func tile(_ image: NSImage) -> some View {
        Image(nsImage: image)
            .renderingMode(image.isTemplate ? .template : .original)
            .resizable()
            .scaledToFit()
            .frame(width: 22, height: 22)
            .frame(width: 56, height: 44)
            .background(.quinary, in: Self.tileShape)
            .contentShape(Self.tileShape)
    }

    private static let tileShape = RoundedRectangle(cornerRadius: ThawRadius.control / 2, style: .continuous)

    private func choose(_ image: NSImage?) {
        if let appState {
            LayoutEditUndo.setIcon(image, for: item, appState: appState)
        } else {
            LayoutEditUndo.setIcon(image, for: item, undoManager: nil)
        }
    }

    /// A picked file is drawn at menu bar height whatever its pixel size.
    static func menuBarSize(for size: CGSize) -> CGSize {
        MenuBarItemIconChoices.glyphSize(for: size)
    }
}
