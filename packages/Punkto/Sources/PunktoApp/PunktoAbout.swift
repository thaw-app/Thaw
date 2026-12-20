//
//  PunktoAbout.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import MenuBarModel
import PlatformRuntimeKit
import SwiftUI
import ThawUI
import UniformTypeIdentifiers

/// Runs in its own short-lived process, like the panel.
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

    /// Permissions and the running apps can change while About stays open.
    static func currentDetails(versionInfo: PunktoAboutDetails.Version) async -> PunktoAboutDetails {
        let layoutBookmark = UserDefaults.standard.data(forKey: MenuBarLayoutTableAccess.bookmarkKey)
        let access = await PunktoAboutDetails.Access.read(
            accessibility: PunktoAccessibility.isGranted ? .granted : PunktoAccessibility.isLimited ? .limited : .missing,
            menuBarLayout: {
                PickedFileAccess.checkForDiagnostics(bookmark: layoutBookmark) {
                    // Like Thaw, count a layout table that hasn't been created yet as accessible.
                    RuntimeAgentPositionsDomain.probeCurrentAccess() != .denied
                }
            },
            controlCenterAppList: PunktoNativeHider.appListAccess.diagnosticProbe
        )
        return PunktoAboutDetails.read(
            versionInfo: versionInfo,
            defaults: .standard,
            thawIsRunning: PunktoModel.Environment.isThawRunning,
            access: access
        )
    }

    /// Keep the previous contents until the report is ready. A later copy takes precedence.
    static func copy(to pasteboard: NSPasteboard, ifUnchangedSince change: Int, report: () async -> String) async -> Bool {
        let text = await report()
        guard !Task.isCancelled, pasteboard.changeCount == change else { return false }
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }

    static func run() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let view = PunktoAboutView(versionInfo: .init(info: Bundle.main.infoDictionary ?? [:]))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: PunktoAboutView.size),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        let host = NSHostingView(rootView: view)
        // Stops the page from resizing the window.
        host.sizingOptions = []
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

struct PunktoAboutView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    let versionInfo: PunktoAboutDetails.Version

    @State private var icon = AboutSettingsPane.currentApplicationIcon()
    @State private var copies = 0
    @State private var pasteboardChange = 0
    @State private var showsCopied = false
    @State private var menuAnchor = PunktoMenuAnchor()
    @State private var isSavingLogs = false
    @State private var logError: String?

    static let size = CGSize(width: 400, height: 400)
    private static let iconSize: CGFloat = 96
    private static let nameSize: CGFloat = 48

    private static let repository = URL(string: "https://github.com/thaw-app/Thaw")
    private static let reportBug = URL(string: "https://github.com/thaw-app/Thaw/issues/new?template=3-bug-punkto.yml")
    private static let support = URL(string: "https://github.com/sponsors/stonerl")
    private static let changelog = URL(string: "https://github.com/thaw-app/Thaw/blob/development/packages/Punkto/CHANGELOG.md")
    private static let credits = URL(string: "https://github.com/thaw-app/Thaw/blob/development/CREDITS.md")

    var body: some View {
        VStack(spacing: ThawSpacing.section) {
            identity
            actions
            footer
        }
        .padding(.horizontal, ThawSpacing.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            SettingsPaneBackdrop(material: .sidebar)
                .ignoresSafeArea()
        }
        .overlay(alignment: .bottom) {
            if isSavingLogs {
                ProgressView().controlSize(.small).padding(ThawSpacing.base)
            }
        }
        .onChange(of: colorScheme, initial: true) {
            icon = AboutSettingsPane.currentApplicationIcon()
        }
        .task(id: copies) {
            guard copies > 0 else { return }
            showsCopied = false
            let copied = await PunktoAbout.copy(to: .general, ifUnchangedSince: pasteboardChange) {
                await PunktoAbout.currentDetails(versionInfo: versionInfo).text
            }
            guard copied else { return }
            showsCopied = true
            // VoiceOver doesn't reread the button's new label.
            ThawAnnouncement.post(String(localized: "Copied", bundle: .module))
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            showsCopied = false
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

    private var identity: some View {
        VStack(spacing: ThawSpacing.gutter) {
            VStack(spacing: ThawSpacing.base) {
                HStack(spacing: ThawSpacing.inset) {
                    Text(verbatim: "Punkto")
                        .font(.system(size: Self.nameSize, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    Image(nsImage: icon)
                        .resizable()
                        .scaledToFit()
                        .frame(width: Self.iconSize, height: Self.iconSize)
                        .accessibilityHidden(true)
                }
                Text("Hides the menu bar apps you choose.", bundle: .module)
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            version
        }
    }

    private var version: some View {
        HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.row) {
            VStack(spacing: ThawSpacing.tight) {
                // Labeling the selectable text itself overflows the stack under VoiceOver.
                Text(verbatim: "\(versionInfo.version) (\(versionInfo.build)) · \(versionInfo.commit)")
                    .font(ThawType.detail)
                    .monospaced()
                    .foregroundStyle(ThawInk.supporting)
                    .textSelection(.enabled)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(
                        "Version \(versionInfo.version), build \(versionInfo.build), commit \(versionInfo.commit)",
                        bundle: .module
                    ))
                Text("Built on Thaw \(versionInfo.thawVersion)", bundle: .module)
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
            }
            Button {
                pasteboardChange = NSPasteboard.general.changeCount
                copies += 1
            } label: {
                Image(systemName: showsCopied ? "checkmark" : "doc.on.doc")
                    .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
            }
            .buttonStyle(.settingsGlass)
            .controlSize(.small)
            .help(Text(showsCopied ? "Copied" : "Copy the version and how Punkto is set up, for a bug report", bundle: .module))
            .accessibilityLabel(Text(showsCopied ? "Copied" : "Copy version information", bundle: .module))
        }
    }

    private var actions: some View {
        ThawActionGroup {
            Button(LocalizedStringResource("What’s New", bundle: .module)) { open(Self.changelog) }
            Button(LocalizedStringResource("Report a Bug", bundle: .module)) { open(Self.reportBug) }
            // A SwiftUI Menu wouldn't take the group's style.
            Button(action: showMoreMenu) {
                Text(Image(systemName: "ellipsis"))
            }
            .help(Text("More about Punkto", bundle: .module))
            .accessibilityLabel(Text("More about Punkto", bundle: .module))
            .background { PunktoMenuAnchorView(anchor: menuAnchor).accessibilityHidden(true) }
        }
        .buttonStyle(.thawGrouped)
    }

    private var footer: some View {
        HStack(spacing: ThawSpacing.inset) {
            Button { open(Self.repository) } label: { Text("Source Code", bundle: .module).underline() }
            Text(verbatim: "·").accessibilityHidden(true)
            Button { open(Self.credits) } label: { Text("Credits", bundle: .module).underline() }
            Text(verbatim: "·").accessibilityHidden(true)
            Button { open(Self.support) } label: { Text("Support Thaw", bundle: .module).underline() }
        }
        .buttonStyle(.thawLink)
        .font(ThawType.footnote)
        .foregroundStyle(ThawInk.supporting)
    }

    private func open(_ url: URL?) {
        if let url { openURL(url) }
    }

    private func showMoreMenu() {
        guard let anchor = menuAnchor.view else { return }
        let menu = NSMenu()
        let saveLogs = ClosureMenuItem(title: String(localized: "Save Logs…", bundle: .module)) { saveLogs() }
        saveLogs.image = NSImage(systemSymbolName: "doc.text", accessibilityDescription: nil)
        menu.addItem(saveLogs)
        // Unflipped, so minY is the bottom edge.
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: anchor.bounds.minY), in: anchor)
    }

    private func saveLogs() {
        guard !isSavingLogs else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = PunktoLogs.fileName(at: .now)
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let subsystem = Bundle.main.bundleIdentifier ?? "org.thaw.punkto"
        isSavingLogs = true
        Task {
            defer { isSavingLogs = false }
            do {
                let text = await PunktoAbout.currentDetails(versionInfo: versionInfo).text
                guard !Task.isCancelled else { return }
                try await PunktoLogs.save(to: url, details: text, subsystem: subsystem)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                logError = error.localizedDescription
            }
        }
    }
}

@MainActor
private final class PunktoMenuAnchor {
    weak var view: NSView?
}

private struct PunktoMenuAnchorView: NSViewRepresentable {
    let anchor: PunktoMenuAnchor

    func makeNSView(context _: Context) -> NSView {
        let view = NSView()
        anchor.view = view
        return view
    }

    func updateNSView(_ nsView: NSView, context _: Context) {
        anchor.view = nsView
    }
}

#if DEBUG
    #Preview("About") {
        PunktoAboutView(versionInfo: .init(info: [
            "CFBundleShortVersionString": "0.1.2", "CFBundleVersion": "3",
            "ThawVersion": "3.0.0", "GitCommitSHA": "b7a2ecf",
        ]))
        .frame(width: PunktoAboutView.size.width, height: PunktoAboutView.size.height)
    }
#endif
