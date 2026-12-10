//
//  PunktoAbout.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI
import UniformTypeIdentifiers

/// About Punkto: a small window in its own short-lived process, like the panel, so the menu bar
/// process never pays for it. Laid out like Thaw's About, from the same ThawUI pieces, and smaller.
enum PunktoAbout {
    nonisolated static let argument = "--about"

    /// Starts the About process. The panel calls this, then quits.
    static func open() {
        guard let executable = Bundle.main.executableURL else { return }
        let process = Process()
        process.executableURL = executable
        process.arguments = [argument]
        do {
            try process.run()
        } catch {
            PunktoModel.log.error("About didn't start: \(error.localizedDescription, privacy: .public)")
        }
    }

    static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let details = PunktoAboutDetails.read(
            info: Bundle.main.infoDictionary ?? [:],
            defaults: .standard,
            accessibilityGranted: PunktoAccessibility.isGranted
        )
        let host = NSHostingView(rootView: PunktoAboutView(details: details))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: host.fittingSize),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.center()
        let closing = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { _ in exit(0) }
        // Punkto is never the active app on its own, so the window is brought forward explicitly.
        app.activate()
        window.orderFrontRegardless()
        window.makeKey()
        withExtendedLifetime((window, closing)) {
            app.run()
        }
    }
}

/// The About window's content: the identity, the version, what a bug report needs, and where to go next.
struct PunktoAboutView: View {
    @Environment(\.openURL) private var openURL

    let details: PunktoAboutDetails

    @State private var isSavingLogs = false
    @State private var logError: String?
    /// Raised by each copy, so a second click restarts the confirmation.
    @State private var copies = 0
    @State private var showsCopied = false

    /// Thaw's About sets its name at half the icon's height, so the name doesn't outweigh it.
    private static let iconSize: CGFloat = 80
    private static let nameSize: CGFloat = 40

    private static let sourceCode = URL(string: "https://github.com/thaw-app/Thaw")
    private static let reportBug = URL(string: "https://github.com/thaw-app/Thaw/issues")

    var body: some View {
        VStack(spacing: ThawSpacing.section) {
            VStack(spacing: ThawSpacing.base) {
                HStack(spacing: ThawSpacing.inset) {
                    Text(verbatim: details.name)
                        .font(.system(size: Self.nameSize, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    // Drawn from the catalog: macOS hands back only the light face of the app's icon.
                    Image("AboutIcon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: Self.iconSize, height: Self.iconSize)
                        .accessibilityHidden(true)
                }
                Text("Hides the menu bar apps you choose. From the makers of Thaw.", bundle: .module)
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: "\(details.version) (\(details.build))")
                .font(ThawType.detail)
                .monospaced()
                .foregroundStyle(ThawInk.supporting)
                .textSelection(.enabled)
            VStack(spacing: ThawSpacing.base) {
                ThawActionGroup {
                    if let url = Self.sourceCode {
                        Button(LocalizedStringResource("Source Code", bundle: .module)) { openURL(url) }
                    }
                    if let url = Self.reportBug {
                        Button(LocalizedStringResource("Report a Bug", bundle: .module)) { openURL(url) }
                    }
                }
                .buttonStyle(.thawGrouped)
                // Both buttons open Thaw's repository, which would look like the wrong place.
                HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.tight) {
                    Image(systemName: "info.circle")
                        .accessibilityHidden(true)
                    Text("Punkto is built from Thaw's code and lives in Thaw's repository, so a bug fixed for one is fixed for both.", bundle: .module)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(ThawType.footnote)
                .foregroundStyle(ThawInk.supporting)
            }
            HStack(spacing: ThawSpacing.base) {
                ThawActionGroup {
                    Button(action: copyDetails) {
                        // Both labels take space, so the button keeps its width while it confirms.
                        ZStack {
                            Text("Copy Details", bundle: .module).opacity(showsCopied ? 0 : 1)
                            Label(LocalizedStringResource("Copied", bundle: .module), systemImage: "checkmark").opacity(showsCopied ? 1 : 0)
                        }
                    }
                    .accessibilityLabel(Text(showsCopied ? "Copied" : "Copy Details", bundle: .module))
                    Button(LocalizedStringResource("Save Logs…", bundle: .module), action: saveLogs)
                        .disabled(isSavingLogs)
                }
                .buttonStyle(.thawGrouped)
                if isSavingLogs {
                    ProgressView().controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 40)
        .padding(.top, 44)
        .padding(.bottom, 32)
        .frame(width: 380)
        .background {
            SettingsPaneBackdrop(material: .sidebar)
                .ignoresSafeArea()
        }
        // Glass controls are capsules, as in Thaw's windows.
        .buttonBorderShape(.capsule)
        .task(id: copies) {
            guard copies > 0 else { return }
            withAnimation(.easeOut(duration: 0.15)) { showsCopied = true }
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.2)) { showsCopied = false }
        }
        .alert(Text("Punkto couldn't save its logs", bundle: .module), isPresented: Binding(
            get: { logError != nil },
            set: { if !$0 { logError = nil } }
        )) {
            Button(LocalizedStringResource("OK", bundle: .module), role: .cancel) {}
        } message: {
            Text(verbatim: logError ?? "")
        }
    }

    private func copyDetails() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(details.text, forType: .string)
        copies += 1
        AccessibilityNotification.Announcement("Details copied").post()
    }

    private func saveLogs() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = PunktoLogs.fileName(at: .now)
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let subsystem = Bundle.main.bundleIdentifier ?? "org.thaw.punkto"
        isSavingLogs = true
        Task {
            defer { isSavingLogs = false }
            do {
                try await PunktoLogs.save(to: url, details: details.text, subsystem: subsystem)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                logError = error.localizedDescription
            }
        }
    }
}

#if DEBUG
    #Preview("About") {
        PunktoAboutView(details: PunktoAboutDetails(
            name: "Punkto",
            version: "0.1.0",
            build: "1",
            macOS: "Version 27.3",
            hidingMethod: .full,
            hidingFailed: false,
            hiddenCount: 3,
            showsBar: true,
            usesOrderEngine: false,
            accessibilityGranted: true
        ))
    }
#endif
