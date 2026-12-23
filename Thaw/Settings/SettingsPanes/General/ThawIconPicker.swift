//
//  ThawIconPicker.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3
//

import SwiftUI
import ThawUI

/// The menu bar icon picker, including the custom-image importer and the
/// template-rendering toggle that only applies to a custom icon.
struct ThawIconPicker: View {
    @Environment(AppState.self) private var appState
    @Bindable var settings: GeneralSettings
    var library = IconLibrary.shared

    @State private var isImportingCustomThawIcon = false
    @State private var isChoosingFromLibrary = false
    @State private var presentedError: LocalizedErrorWrapper?

    var body: some View {
        let labelKey: LocalizedStringResource = "\(Constants.displayName) icon"

        ThawMenu(labelKey) {
            ForEach(ControlItemImageSet.userSelectableThawIcons) { imageSet in
                Button {
                    settings.thawIcon = imageSet
                    reportIconPersistenceFailure()
                } label: {
                    menuItem(for: imageSet)
                }
            }
            if let lastCustomThawIcon = settings.lastCustomThawIcon {
                Button {
                    settings.thawIcon = lastCustomThawIcon
                    reportIconPersistenceFailure()
                } label: {
                    menuItem(for: lastCustomThawIcon)
                }
            }

            Divider()

            Button("Choose image…") {
                isImportingCustomThawIcon = true
            }
            if library.hasIcons {
                Button("Choose from your icons…") {
                    isChoosingFromLibrary = true
                }
            }
        } title: {
            menuItem(for: settings.thawIcon)
        }
        .annotation("Choose a custom icon to show in the menu bar.")
        .fileImporter(
            isPresented: $isImportingCustomThawIcon,
            allowedContentTypes: [.image]
        ) { result in
            do {
                try Self.choose(result.get().contentsOfPickedFile(), settings: settings)
                reportIconPersistenceFailure()
            } catch {
                presentedError = LocalizedErrorWrapper(error)
            }
        }
        .iconLibrarySheet(isPresented: $isChoosingFromLibrary, library: library) { choice in
            Self.choose(choice.data, isTemplate: choice.isTemplate, settings: settings)
            reportIconPersistenceFailure()
        }
        .refreshesIconLibrary(library)
        .errorAlert($presentedError)

        if case .custom = settings.thawIcon.name {
            Toggle("Custom icon uses dynamic appearance", isOn: $settings.customThawIconIsTemplate)
                .settingsSearchAnchor("general.customThawIconIsTemplate")
                .annotation {
                    Text(
                        """
                        Display the icon as a monochrome image that dynamically adjusts to match \
                        the menu bar's appearance. This setting removes all color from the icon, \
                        but ensures consistent rendering with both light and dark backgrounds.
                        """
                    )
                    .padding(.trailing, 50)
                }
        }
    }

    /// Makes picked image data the custom icon. A library icon also sets whether it draws in
    /// the menu bar's own color; a picked file leaves that switch as it is.
    static func choose(_ data: Data, isTemplate: Bool? = nil, settings: GeneralSettings) {
        if let isTemplate {
            settings.customThawIconIsTemplate = isTemplate
        }
        settings.thawIcon = ControlItemImageSet(name: .custom, image: .data(data))
    }

    /// Reports an icon the settings model could not write. Without this the
    /// menu bar shows the chosen icon while the stored one is unchanged, and
    /// the choice is gone after the next launch with nothing said.
    private func reportIconPersistenceFailure() {
        guard let error = settings.takeThawIconPersistenceError() else { return }
        presentedError = LocalizedErrorWrapper(error)
    }

    private func menuItem(for imageSet: ControlItemImageSet) -> some View {
        Label {
            Text(imageSet.name.localized)
        } icon: {
            if let image = imageSet.settingsImage(for: appState) {
                image
            }
        }
    }
}

extension ControlItemImageSet {
    /// The icon as Settings draws it: its image while items are hidden, with a custom one fitted to 18 points.
    func settingsImage(for appState: AppState) -> Image? {
        hidden.settingsImage(dataIsTemplate: appState.settings.customThawIconIsTemplate)
    }
}

extension ControlItemImage {
    /// The image as Settings draws it, with picked image data fitted to 18 points.
    func settingsImage(dataIsTemplate: Bool) -> Image? {
        guard let nsImage = nsImage(dataIsTemplate: dataIsTemplate) else { return nil }
        guard case .data = self else { return Image(nsImage: nsImage) }
        return Image(size: CGSize(width: 18, height: 18)) { context in
            context.draw(Image(nsImage: nsImage), in: context.clipBoundingRect)
        }
    }
}

#if DEBUG
    #Preview("Thaw icon") {
        GeneralSettingsPreview { appState in
            ThawIconPicker(settings: appState.settings.general)
        }
    }
#endif
