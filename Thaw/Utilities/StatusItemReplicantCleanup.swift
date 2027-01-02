//
//  StatusItemReplicantCleanup.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

/// Frees the status item copies that AppKit leaks on macOS 26.
///
/// AppKit copies an app's status items while the menu bar is inactive, then
/// discards the copies but leaves an observer that retains their views. Each
/// copy of a collapsed section divider holds several megabytes of snapshots.
@MainActor
enum StatusItemReplicantCleanup {
    private static let installer: Void = {
        let selector = #selector(NSView.viewDidMoveToWindow)
        guard
            #available(macOS 26.0, *),
            let replicantClass: AnyClass = NSClassFromString("NSStatusItemReplicantView"),
            let method = class_getInstanceMethod(replicantClass, selector)
        else {
            return
        }

        let original = unsafeBitCast(method_getImplementation(method), to: (@convention(c) (NSView, Selector) -> Void).self)
        let didMove: @convention(block) (NSView) -> Void = { view in
            original(view, selector)
            guard view.window == nil else { return }

            // A view moving between windows can briefly have no window.
            DispatchQueue.main.async { [weak view] in
                guard let view, view.window == nil else { return }
                // AppKit retains the old content view, keeping the replicant's snapshots alive.
                view.removeFromSuperview()
            }
        }
        class_replaceMethod(replicantClass, selector, imp_implementationWithBlock(didMove), method_getTypeEncoding(method))
    }()

    static func install() {
        _ = installer
    }
}
