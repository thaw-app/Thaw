//
//  IconLibrarySection.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import Observation
import SwiftUI
import ThawUI
import UniformTypeIdentifiers

/// The icon packs the image pickers offer: add a folder or images as a pack, remove a pack,
/// or open the library folder in Finder.
struct IconLibrarySection: View {
    let openFolder: @MainActor (URL) -> Void

    @State private var changes: IconLibraryChanges
    @State private var isImporting = false
    @State private var importsFolder = false
    @State private var pickedFiles: [URL] = []
    @State private var packName = ""
    @State private var packToRemove: IconLibrary.Pack?

    init(library: IconLibrary = .shared, openFolder: @escaping @MainActor (URL) -> Void = { NSWorkspace.shared.open($0) }) {
        self.openFolder = openFolder
        _changes = State(initialValue: IconLibraryChanges(library: library))
    }

    private var library: IconLibrary {
        changes.library
    }

    var body: some View {
        ThawSection("Your icons") {
            LabeledContent {
                HStack(spacing: ThawSpacing.base) {
                    if changes.isWorking {
                        ProgressView().controlSize(.small)
                    }
                    ThawActionGroup {
                        Button("Add Folder…") {
                            importsFolder = true
                            isImporting = true
                        }
                        Button("Add Images…") {
                            importsFolder = false
                            isImporting = true
                        }
                        Button("Show in Finder") {
                            changes.showFolder(using: openFolder)
                        }
                    }
                    .buttonStyle(.thawGrouped)
                    .disabled(changes.isWorking)
                }
            } label: {
                ThawRowLabel("Icon packs", detail: "Icons you add here can be chosen wherever you pick an image for the menu bar.")
            }
            .settingsSearchAnchor("general.iconLibrary")

            if let status = changes.status {
                Text(status)
                    .font(ThawType.footnote)
                    .foregroundStyle(ThawInk.supporting)
            }

            ForEach(library.packs) { pack in
                LabeledContent {
                    HStack(spacing: ThawSpacing.inset) {
                        Text(IconLibraryChanges.iconCount(pack.icons.count))
                            .foregroundStyle(ThawInk.supporting)
                        Button {
                            packToRemove = pack
                        } label: {
                            Image(systemName: "trash")
                                .hoverWashIcon()
                        }
                        .buttonStyle(.plain)
                        .disabled(changes.isWorking)
                        .help("Remove this pack")
                        .accessibilityLabel("Remove this pack")
                    }
                } label: {
                    Text(verbatim: pack.name)
                }
            }
        }
        .refreshesIconLibrary(library)
        .fileImporter(
            isPresented: $isImporting,
            allowedContentTypes: importsFolder ? [.folder] : [.image, .pdf],
            allowsMultipleSelection: !importsFolder
        ) { result in
            do {
                let urls = try result.get()
                if importsFolder, let folder = urls.first {
                    Task { await changes.importFolder(folder) }
                } else if !urls.isEmpty {
                    packName = IconLibraryFolder.defaultPackName
                    pickedFiles = urls
                }
            } catch {
                changes.error = LocalizedErrorWrapper(error)
            }
        }
        .alert("Add to which pack?", isPresented: Binding(get: { !pickedFiles.isEmpty }, set: { if !$0 { pickedFiles = [] } })) {
            TextField("Pack name", text: $packName)
            Button("Add") {
                let files = pickedFiles
                let name = packName
                pickedFiles = []
                Task { await changes.importFiles(files, intoPackNamed: name) }
            }
            Button("Cancel", role: .cancel) {
                pickedFiles = []
            }
        } message: {
            Text("An existing pack with this name gets the new icons.")
        }
        .alert(
            String(localized: "Remove “\(packToRemove?.name ?? "")”?"),
            isPresented: Binding(get: { packToRemove != nil }, set: { if !$0 { packToRemove = nil } })
        ) {
            Button("Remove", role: .destructive) {
                if let pack = packToRemove {
                    packToRemove = nil
                    Task { await changes.remove(pack) }
                }
            }
            Button("Cancel", role: .cancel) {
                packToRemove = nil
            }
        } message: {
            Text("Its folder moves to the Trash. Icons you already chose stay as they are.")
        }
        .errorAlert(Bindable(changes).error)
    }
}

/// What the section's buttons do to the library, and what it says afterwards.
@MainActor
@Observable
final class IconLibraryChanges {
    let library: IconLibrary
    private(set) var isWorking = false
    private(set) var status: String?
    var error: LocalizedErrorWrapper?

    init(library: IconLibrary) {
        self.library = library
    }

    func importFolder(_ folder: URL) async {
        await perform { try await self.library.importFolder(folder) }
    }

    func importFiles(_ files: [URL], intoPackNamed name: String) async {
        await perform { try await self.library.importFiles(files, intoPackNamed: name) }
    }

    func remove(_ pack: IconLibrary.Pack) async {
        await perform {
            try await self.library.remove(pack)
            return nil
        }
    }

    /// Opens the library folder, making it first if nothing was added yet.
    func showFolder(using open: (URL) -> Void) {
        do {
            try FileManager.default.createDirectory(at: library.directory, withIntermediateDirectories: true)
            open(library.directory)
        } catch {
            self.error = LocalizedErrorWrapper(error)
        }
    }

    private func perform(_ work: () async throws -> IconLibrary.ImportSummary?) async {
        isWorking = true
        status = nil
        do {
            status = try await work().map(Self.message(for:))
        } catch {
            self.error = LocalizedErrorWrapper(error)
        }
        isWorking = false
    }

    static func iconCount(_ count: Int) -> String {
        String(AttributedString(localized: "^[\(count) icon](inflect: true)").characters)
    }

    /// What an import did, in one or more sentences.
    static func message(for summary: IconLibrary.ImportSummary) -> String {
        var sentences: [String] = []
        if summary.added > 0 {
            sentences.append(String(localized: "Added \(iconCount(summary.added)) to \(summary.packName)."))
        }
        if summary.skipped > 0 {
            sentences.append(String(
                AttributedString(localized: "^[\(summary.skipped) file](inflect: true) couldn’t be read as an image.").characters
            ))
        }
        let limits = IconLibraryFolder.Limits.standard
        if summary.tooLarge > 0 {
            sentences.append(String(AttributedString(
                localized: "Skipped ^[\(summary.tooLarge) file](inflect: true) larger than \(limits.sourceByteCount / 1024 / 1024) MB."
            ).characters))
        }
        if summary.overLimit > 0 {
            sentences.append(String(localized: """
            \(iconCount(summary.overLimit)) didn’t fit: a pack holds up to \(limits.iconsPerPack) icons \
            and the library up to \(limits.libraryByteCount / 1024 / 1024) MB.
            """))
        }
        return sentences.isEmpty ? String(localized: "No images were found.") : sentences.joined(separator: " ")
    }
}
