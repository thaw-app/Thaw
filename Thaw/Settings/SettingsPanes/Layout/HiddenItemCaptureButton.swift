//
//  HiddenItemCaptureButton.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// A line of text with Capture Hidden Items at its end, beside the Layout page's editor.
struct HiddenItemCaptureFooter<Leading: View, Trailing: View>: View {
    /// Nil while the bars are locked, when dragging does nothing.
    let text: Text?
    /// The rest of the explanation, behind an info button after the text.
    var more: LocalizedStringResource?
    /// Where Settings search lands for the button, on the page that has one.
    var searchAnchor: String?
    /// What comes before Capture.
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    @State private var isShowingMore = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.base) {
            if let text {
                text
                    .font(ThawType.footnote)
                    .foregroundStyle(ThawInk.supporting)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let more {
                moreButton(more)
            }
            Spacer(minLength: ThawSpacing.base)
            leading
            if let searchAnchor {
                HiddenItemCaptureButton()
                    .settingsSearchAnchor(searchAnchor)
            } else {
                HiddenItemCaptureButton()
            }
            trailing
        }
        // A section footer inks its content grey, which made these working buttons read as disabled.
        .foregroundStyle(.primary)
    }

    private func moreButton(_ more: LocalizedStringResource) -> some View {
        Button {
            isShowingMore = true
        } label: {
            Image(systemName: "info.circle")
                .font(ThawType.footnote)
                .foregroundStyle(ThawInk.supporting)
        }
        .buttonStyle(.plain)
        .help(Text("More about moving items"))
        .accessibilityLabel(Text("More about moving items"))
        .popover(isPresented: $isShowingMore, arrowEdge: .bottom) {
            SettingsPopoverText(text: more, width: 320)
        }
    }
}

extension HiddenItemCaptureFooter where Leading == EmptyView {
    init(text: Text?, more: LocalizedStringResource? = nil, searchAnchor: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.init(text: text, more: more, searchAnchor: searchAnchor, leading: { EmptyView() }, trailing: trailing)
    }
}

/// Takes new pictures of the Hidden and Always Hidden items, and says how it went.
struct HiddenItemCaptureButton: View {
    @Environment(AppState.self) private var appState

    @State private var result: String?
    @State private var isOptionDown = false
    /// Read when the items or their pictures change and after a capture, so drawing doesn't walk them.
    @State private var needsPictures = false

    var body: some View {
        let title = Self.title(retakingAll: isOptionDown)
        // The hidden title keeps the button's full width, so the text beside it doesn't rewrap while the button folds.
        Button(title) { /* Never clicked: it only holds the space. */ }
            .buttonStyle(.settingsGlass)
            .hidden()
            .overlay(alignment: .trailing) {
                ThawProgressButton(title, done: "Done", failed: "Nothing was captured", announcesResult: false, action: capture)
            }
            .help("Takes pictures of your Hidden and Always Hidden items that have none or a poor one. Hold Option to retake every picture. They may appear in the menu bar for a moment, and with the Native hiding method other icons can move.")
            .background {
                if needsPictures {
                    Capsule(style: .continuous)
                        .fill(Color.accentColor.opacity(0.22))
                        .accessibilityHidden(true)
                }
            }
            .thawAnimation(ThawMotion.quick, value: needsPictures, reduced: .fade)
            .onChange(of: appState.itemInventory.itemCache, initial: true) { syncNeed() }
            .onChange(of: appState.imageCache.capturesByTag.mapValues { ObjectIdentifier($0.cgImage) }) { syncNeed() }
            .onChange(of: appState.mirroredLayout?.conditions.hiddenItemsNeedPictures) { syncNeed() }
            .onModifierKeysChanged(mask: .option) { _, keys in
                isOptionDown = keys.contains(.option)
            }
            .popover(isPresented: isShowingResult) {
                Text(result ?? "")
                    .font(ThawType.detail)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 280, alignment: .leading)
                    .padding(ThawSpacing.base)
            }
    }

    private var isShowingResult: Binding<Bool> {
        Binding(get: { result != nil }, set: { if !$0 { result = nil } })
    }

    private struct NothingCaptured: Error {}

    private func capture() async throws {
        result = nil
        let retakingAll = Self.retakesAll(modifierFlags: NSEvent.modifierFlags)
        let outcome = if let remote = appState.layoutRemote {
            try await remote.perform(.capture(retakingAll: retakingAll)).capture
        } else {
            await appState.imageCache.captureHiddenItems(retakingAll: retakingAll)
        }
        syncNeed()
        let message = Self.message(for: outcome)
        result = message
        AccessibilityAnnouncements.post(message)
        guard Self.succeeded(outcome) else { throw NothingCaptured() }
    }

    private func syncNeed() {
        needsPictures = appState.mirroredLayout?.conditions.hiddenItemsNeedPictures ?? appState.imageCache.hiddenItemsNeedPictures
    }

    /// Whether the capture ran and left something with a picture, or had nothing to do.
    static func succeeded(_ result: HiddenItemCaptureResult?) -> Bool {
        guard let result, !result.barIsFull else { return false }
        return result.captured > 0 || result.kept > 0 || result.total == 0
    }

    /// Option-click retakes every picture; a plain click leaves good ones alone.
    static func retakesAll(modifierFlags: NSEvent.ModifierFlags) -> Bool {
        modifierFlags.contains(.option)
    }

    /// The title says what a click does now, as a menu item's Option alternate does.
    static func title(retakingAll: Bool) -> LocalizedStringResource {
        retakingAll ? "Retake All Pictures" : "Capture Hidden Items"
    }

    static func message(for result: HiddenItemCaptureResult?) -> String {
        guard let result else {
            return String(localized: "\(Constants.displayName) needs Screen Recording permission to capture items.")
        }
        guard !result.barIsFull else {
            return String(localized: "The menu bar is full on this display, so \(Constants.displayName) can't show your hidden items to take their pictures. Move some Visible items to Hidden, then try again.")
        }
        let kept = result.kept > 0
            ? " " + String(localized: "Left \(result.kept) good pictures as they were. Option-click to retake them too.")
            : ""
        guard !result.missing.isEmpty else {
            return String(localized: "Captured \(result.captured) of \(result.total) items.") + kept
        }
        let names = result.missing.formatted(.list(type: .and))
        return String(localized: "Captured \(result.captured) of \(result.total) items. No new picture for: \(names).") + kept
    }
}
