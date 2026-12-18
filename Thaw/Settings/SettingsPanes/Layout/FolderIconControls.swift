//
//  FolderIconControls.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// A folder icon's symbol, Thaw icon or picked image, chosen the way the Thaw icon is, and its color.
/// No color draws it in the menu bar's own ink, like every other item.
struct FolderIconControls: View {
    let groupID: UUID
    let folders: GroupFolders

    @State private var isImporting = false
    @State private var presentedError: LocalizedErrorWrapper?

    private var style: GroupFolders.Style {
        folders.style(for: groupID)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.base) {
            HStack(spacing: ThawSpacing.base) {
                Text("Folder icon")
                    .font(ThawType.detail)
                    .foregroundStyle(.secondary)
                iconMenu
                if style.takesColor {
                    colorControls
                }
                Spacer()
            }
            if style.showsPickedImage {
                Toggle("Custom icon uses dynamic appearance", isOn: binding(\.customIsTemplate))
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
                let data = try StoredImageData.prepared(result.get().contentsOfPickedFile())
                update { $0.choose(.data(data)) }
            } catch {
                presentedError = LocalizedErrorWrapper(error)
            }
        }
        .errorAlert($presentedError)
    }

    private var iconMenu: some View {
        ThawMenu {
            Picker("Folder icon", selection: Binding(
                get: { style.image },
                set: { image in update { $0.choose(image) } }
            )) {
                ForEach(GroupFolders.Style.symbols, id: \.self) { symbol in
                    Label {
                        Text(verbatim: symbol)
                    } icon: {
                        Image(systemName: symbol)
                    }
                    .labelStyle(.iconOnly)
                    .tag(ControlItemImage.symbol(symbol))
                }
                Divider()
                ForEach(GroupFolders.Style.thawIcons) { icon in
                    menuItem(icon.name.localized, image: icon.hidden)
                        .tag(icon.hidden)
                }
                if let picked = style.lastCustomImage {
                    menuItem(ControlItemImageSet.Name.custom.localized, image: .data(picked))
                        .tag(ControlItemImage.data(picked))
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()

            Divider()

            Button("Choose image…") {
                isImporting = true
            }
        } title: {
            Label {
                Text("Folder icon")
            } icon: {
                style.image.settingsImage(dataIsTemplate: style.customIsTemplate)
                    ?? Image(systemName: GroupFolders.Style.defaultSymbol)
            }
            .labelStyle(.iconOnly)
        }
    }

    @ViewBuilder
    private var colorControls: some View {
        Toggle("Color", isOn: Binding(
            get: { style.color != nil },
            set: { isOn in update { $0.color = isOn ? .systemBlue : nil } }
        ))
        if let color = style.color {
            ColorPicker(
                "Folder color",
                selection: Binding(
                    get: { Color(nsColor: color) },
                    set: { newColor in update { $0.color = NSColor(newColor) } }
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

    private func binding<Value>(_ keyPath: WritableKeyPath<GroupFolders.Style, Value>) -> Binding<Value> {
        Binding(
            get: { style[keyPath: keyPath] },
            set: { value in update { $0[keyPath: keyPath] = value } }
        )
    }

    private func update(_ change: (inout GroupFolders.Style) -> Void) {
        var updated = style
        change(&updated)
        folders.setStyle(updated, for: groupID)
    }
}
