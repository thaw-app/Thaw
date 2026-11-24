//
//  PunktoAbout.swift
//  Project: Punkto
//
//  Copyright (Punkto) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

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
        let info = Bundle.main.infoDictionary ?? [:]
        let host = NSHostingView(rootView: PunktoAboutView(
            name: info["CFBundleDisplayName"] as? String ?? "Punkto",
            version: info["CFBundleShortVersionString"] as? String ?? "?",
            build: info["CFBundleVersion"] as? String ?? "?"
        ))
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

/// The About window's content: the identity, the version, and where to go next.
struct PunktoAboutView: View {
    @Environment(\.openURL) private var openURL

    let name: String
    let version: String
    let build: String

    /// Thaw's About sets its name at half the icon's height, so the name doesn't outweigh it.
    private static let iconSize: CGFloat = 80
    private static let nameSize: CGFloat = 40

    private static let sourceCode = URL(string: "https://github.com/thaw-app/Thaw")
    private static let reportBug = URL(string: "https://github.com/thaw-app/Thaw/issues")

    var body: some View {
        VStack(spacing: ThawSpacing.section) {
            VStack(spacing: ThawSpacing.base) {
                HStack(spacing: ThawSpacing.inset) {
                    Text(verbatim: name)
                        .font(.system(size: Self.nameSize, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                    // Drawn from the catalog: macOS hands back only the light face of the app's icon.
                    Image("AboutIcon")
                        .resizable()
                        .scaledToFit()
                        .frame(width: Self.iconSize, height: Self.iconSize)
                        .accessibilityHidden(true)
                }
                Text("Hides the menu bar items you choose. From the makers of Thaw.")
                    .font(ThawType.detail)
                    .foregroundStyle(ThawInk.supporting)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(verbatim: "\(version) (\(build))")
                .font(ThawType.detail)
                .monospaced()
                .foregroundStyle(ThawInk.supporting)
                .textSelection(.enabled)
            ThawActionGroup {
                if let url = Self.sourceCode {
                    Button("Source Code") { openURL(url) }
                }
                if let url = Self.reportBug {
                    Button("Report a Bug") { openURL(url) }
                }
            }
            .buttonStyle(.thawGrouped)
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
    }
}

#if DEBUG
    #Preview("About") {
        PunktoAboutView(name: "Punkto", version: "0.1.0", build: "1")
    }
#endif
