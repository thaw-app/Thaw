//
//  MenuBarIconControls.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// An item's symbol, Thaw icon or picked image, chosen the way the Thaw icon is, and its color.
/// No color draws it in the menu bar's own ink, like every other item.
struct MenuBarIconControls: View {
    let title: LocalizedStringKey
    let colorTitle: LocalizedStringKey
    @Binding var style: GroupFolders.Style
    var fallbackSymbol = GroupFolders.Style.defaultSymbol
    /// The icon of the app the item opens, offered as one more choice when there is one.
    var appIcon: NSImage?
    var usesAppIcon: Binding<Bool> = .constant(false)
    var library = IconLibrary.shared

    @State private var isImporting = false
    @State private var isChoosingFromLibrary = false
    @State private var presentedError: LocalizedErrorWrapper?

    private enum Choice: Hashable {
        case appIcon
        case image(ControlItemImage)
    }

    private var showsAppIcon: Bool {
        usesAppIcon.wrappedValue && appIcon != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.base) {
            HStack(spacing: ThawSpacing.base) {
                Text(title)
                    .font(ThawType.detail)
                    .foregroundStyle(.secondary)
                iconMenu
                if !showsAppIcon, style.takesColor {
                    colorControls
                }
                Spacer()
            }
            if !showsAppIcon, style.showsPickedImage {
                Toggle("Custom icon uses dynamic appearance", isOn: $style.customIsTemplate)
                    .help(
                        """
                        Display the icon as a monochrome image that dynamically adjusts to match \
                        the menu bar's appearance. This setting removes all color from the icon, \
                        but ensures consistent rendering with both light and dark backgrounds.
                        """
                    )
            }
        }
        .padding(.leading, ThawSpacing.inset)
        .fileImporter(isPresented: $isImporting, allowedContentTypes: [.image]) { result in
            do {
                try choosePicked(result.get().contentsOfPickedFile())
            } catch {
                presentedError = LocalizedErrorWrapper(error)
            }
        }
        .iconLibrarySheet(isPresented: $isChoosingFromLibrary, library: library) { choice in
            do {
                try choosePicked(choice.data, isTemplate: choice.isTemplate)
            } catch {
                presentedError = LocalizedErrorWrapper(error)
            }
        }
        .refreshesIconLibrary(library)
        .errorAlert($presentedError)
    }

    private func choosePicked(_ data: Data, isTemplate: Bool? = nil) throws {
        var picked = style
        try picked.choosePicked(data, isTemplate: isTemplate)
        usesAppIcon.wrappedValue = false
        style = picked
    }

    private var iconMenu: some View {
        ThawMenu {
            Picker(title, selection: Binding(
                get: { showsAppIcon ? Choice.appIcon : .image(style.image) },
                set: { choice in
                    switch choice {
                    case .appIcon:
                        usesAppIcon.wrappedValue = true
                    case let .image(image):
                        usesAppIcon.wrappedValue = false
                        style.choose(image)
                    }
                }
            )) {
                if let appIcon {
                    Label {
                        Text("App icon")
                    } icon: {
                        Image(nsImage: appIcon)
                    }
                    .tag(Choice.appIcon)
                    Divider()
                }
                ForEach(GroupFolders.Style.symbols, id: \.self) { symbol in
                    Label {
                        Text(verbatim: symbol)
                    } icon: {
                        Image(systemName: symbol)
                    }
                    .labelStyle(.iconOnly)
                    .tag(Choice.image(.symbol(symbol)))
                }
                Divider()
                ForEach(GroupFolders.Style.thawIcons) { icon in
                    menuItem(icon.name.localized, image: icon.hidden)
                        .tag(Choice.image(icon.hidden))
                }
                if let picked = style.lastCustomImage {
                    menuItem(ControlItemImageSet.Name.custom.localized, image: .data(picked))
                        .tag(Choice.image(.data(picked)))
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()

            Divider()

            Button("Choose image…") {
                isImporting = true
            }
            if library.hasIcons {
                Button("Choose from your icons…") {
                    isChoosingFromLibrary = true
                }
            }
        } title: {
            Label {
                Text(title)
            } icon: {
                if showsAppIcon, let appIcon {
                    Image(nsImage: appIcon)
                } else {
                    style.image.settingsImage(dataIsTemplate: style.customIsTemplate)
                        ?? Image(systemName: fallbackSymbol)
                }
            }
            .labelStyle(.iconOnly)
        }
    }

    @ViewBuilder
    private var colorControls: some View {
        Toggle("Color", isOn: Binding(
            get: { style.color != nil },
            set: { isOn in style.color = isOn ? .systemBlue : nil }
        ))
        if let color = style.color {
            ColorPicker(
                colorTitle,
                selection: Binding(
                    get: { Color(nsColor: color) },
                    set: { newColor in style.color = NSColor(newColor) }
                ),
                supportsOpacity: false
            )
            .labelsHidden()
        }
    }

    private func menuItem(_ name: LocalizedStringKey, image: ControlItemImage) -> some View {
        Label {
            Text(name)
        } icon: {
            if let image = image.settingsImage(dataIsTemplate: style.customIsTemplate) {
                image
            }
        }
    }
}

/// A folder's icon, from the same choices.
struct FolderIconControls: View {
    let groupID: UUID
    let folders: GroupFolders

    var body: some View {
        MenuBarIconControls(
            title: "Folder icon",
            colorTitle: "Folder color",
            style: Binding(
                get: { folders.style(for: groupID) },
                set: { folders.setStyle($0, for: groupID) }
            )
        )
    }
}
