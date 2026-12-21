//
//  IconLibraryGrid.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// The library's icons under a "Your icons" heading, grouped by pack, with a name filter.
/// Draws nothing while the library is empty. Hosts put it in their own scroll view.
struct IconLibraryGrid: View {
    let library: IconLibrary
    let onChoose: (IconLibrary.Choice) -> Void

    @State private var filter = ""
    @State private var chooseError: LocalizedErrorWrapper?
    /// The icon being read for the host. A newer press or the grid going away drops it.
    @State private var choosing: Task<Void, Never>?

    private let columns = [GridItem(.adaptive(minimum: 56, maximum: 72), spacing: ThawSpacing.base)]

    var body: some View {
        Group {
            if library.hasIcons {
                VStack(alignment: .leading, spacing: ThawSpacing.inset) {
                    ThawListHeading("Your icons")
                    TextField("Filter by name", text: $filter)
                        .textFieldStyle(.roundedBorder)
                    let packs = Self.filtered(library.packs, by: filter)
                    if packs.isEmpty {
                        Text("No icons match.")
                            .font(ThawType.detail)
                            .foregroundStyle(ThawInk.supporting)
                    }
                    ForEach(packs) { pack in
                        Text(verbatim: pack.name)
                            .font(ThawType.detail)
                            .foregroundStyle(.secondary)
                        LazyVGrid(columns: columns, spacing: ThawSpacing.base) {
                            ForEach(pack.icons) { icon in
                                Button {
                                    choose(icon)
                                } label: {
                                    IconLibraryTile(icon: icon)
                                }
                                .buttonStyle(.plain)
                                .thawRowHover(in: IconLibraryTile.shape)
                                .help(icon.name)
                                .accessibilityLabel(icon.name)
                            }
                        }
                    }
                }
            }
        }
        .refreshesIconLibrary(library)
        .onDisappear {
            choosing?.cancel()
        }
        .errorAlert($chooseError)
    }

    /// Packs whose name matches keep every icon; otherwise only the icons whose name matches.
    static func filtered(_ packs: [IconLibrary.Pack], by filter: String) -> [IconLibrary.Pack] {
        let query = filter.trimmingCharacters(in: .whitespaces)
        return packs.compactMap { pack in
            guard !query.isEmpty, !pack.name.localizedStandardContains(query) else {
                return pack.icons.isEmpty ? nil : pack
            }
            let icons = pack.icons.filter { $0.name.localizedStandardContains(query) }
            return icons.isEmpty ? nil : IconLibrary.Pack(url: pack.url, icons: icons)
        }
    }

    private func choose(_ icon: IconLibrary.Icon) {
        choosing?.cancel()
        choosing = Task {
            do {
                let choice = try await library.choice(for: icon)
                guard !Task.isCancelled else { return }
                onChoose(choice)
            } catch {
                chooseError = LocalizedErrorWrapper(error)
            }
        }
    }
}

/// One icon, drawn from a small thumbnail read off the main thread when the tile appears.
struct IconLibraryTile: View {
    static let shape = RoundedRectangle(cornerRadius: ThawRadius.control / 2, style: .continuous)

    let icon: IconLibrary.Icon

    @State private var thumbnail: CGImage?

    var body: some View {
        Group {
            if let thumbnail {
                Image(decorative: thumbnail, scale: 2)
                    .renderingMode(icon.isTemplate ? .template : .original)
                    .resizable()
                    .scaledToFit()
            } else {
                Color.clear
            }
        }
        .frame(width: 22, height: 22)
        .frame(width: 56, height: 44)
        .background(.quinary, in: Self.shape)
        .contentShape(Self.shape)
        .task(id: icon.url) {
            thumbnail = await Self.thumbnail(at: icon.url)
        }
    }

    /// 22 points at 2x.
    @concurrent
    private nonisolated static func thumbnail(at url: URL) async -> CGImage? {
        IconLibraryFolder.thumbnail(at: url, maximumPixelSize: 44)
    }
}

/// Reads the library again when the view appears and when Thaw comes to the front, so packs
/// added in the other process or in Finder show up.
private struct IconLibraryRefresh: ViewModifier {
    let library: IconLibrary

    func body(content: Content) -> some View {
        content
            .task {
                await library.reload()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task {
                    await library.reload()
                }
            }
    }
}

/// The grid in a sheet, for pickers that offer their choices in a menu.
struct IconLibrarySheet: View {
    let library: IconLibrary
    let onChoose: (IconLibrary.Choice) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.inset) {
            ScrollView {
                IconLibraryGrid(library: library) { choice in
                    onChoose(choice)
                    dismiss()
                }
                .padding(ThawSpacing.tight)
            }
            HStack {
                Spacer()
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(.settingsGlass)
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(ThawSpacing.gutter)
        .frame(width: 460, height: 420)
    }
}

extension View {
    func refreshesIconLibrary(_ library: IconLibrary) -> some View {
        modifier(IconLibraryRefresh(library: library))
    }

    /// Presents the library's icons in a sheet; choosing one hands its data to onChoose.
    func iconLibrarySheet(
        isPresented: Binding<Bool>,
        library: IconLibrary,
        onChoose: @escaping (IconLibrary.Choice) -> Void
    ) -> some View {
        sheet(isPresented: isPresented) {
            IconLibrarySheet(library: library, onChoose: onChoose)
        }
    }
}
