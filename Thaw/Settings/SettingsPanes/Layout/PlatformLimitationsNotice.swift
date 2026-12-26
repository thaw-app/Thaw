//
//  PlatformLimitationsNotice.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import SwiftUI
import ThawUI

/// What macOS 27 does not let Thaw do, behind an info button in the Hiding section,
/// next to the choice it mostly bears on.
struct PlatformLimitationsNotice: View {
    var isFullAvailable = HidingMethod.isFullAvailable
    @State private var isShowingList = false

    var body: some View {
        HStack {
            Button {
                isShowingList = true
            } label: {
                Label("Known macOS 27 limitations", systemImage: "info.circle")
                    .hoverWashLabel()
            }
            .buttonStyle(.plain)
            .padding(.horizontal, -ThawSpacing.tight)
            .help("What macOS 27 does not let \(Constants.displayName) do yet")
            .popover(isPresented: $isShowingList, arrowEdge: .bottom) {
                PlatformLimitationsList(isFullAvailable: isFullAvailable)
                    .frame(width: 420)
                    .padding(ThawSpacing.gutter)
            }
            Spacer()
        }
    }
}

/// The list the info button opens.
struct PlatformLimitationsList: View {
    var isFullAvailable = HidingMethod.isFullAvailable

    var body: some View {
        VStack(alignment: .leading, spacing: ThawSpacing.row) {
            VStack(alignment: .leading, spacing: ThawSpacing.tight) {
                Label("Warning", systemImage: "exclamationmark.triangle.fill")
                    .font(ThawType.caption)
                    .foregroundStyle(.orange)
                Text("Known macOS 27 limitations")
                    .font(ThawType.heading)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            limitation("**Several items from one app:** some apps’ menu bar items cannot be hidden independently with the current macOS 27 mechanism. An item assigned to Hidden can remain visible when another item from the same app is assigned to Visible. To hide them, put all of that app’s items in the same section.")

            if isFullAvailable {
                limitation("**Apple’s own items:** with the Full hiding method, macOS hides Focus, AirDrop, Now Playing, Fast User Switching, Live Activities and the camera indicator whenever any other item is hidden, and never hides Time Machine or the Input menu. Clock and Control Center can only be hidden together with Siri. Choose the Native hiding method to keep them on the menu bar, or turn on Replace Control Center items in the Apple’s Items tab to put \(Constants.displayName) icons in their place, which you can move and hide.")
            }

            limitation("**Moving Apple’s items:** macOS 27 draws them itself, so \(Constants.displayName) has to ask macOS to move them instead of moving them directly. Some refuse to move, and some return to Visible on their own.")

            limitation("**The Native hiding method:** it can’t hide Clock, Control Center or Siri, and macOS may show the screen recording indicator.")

            limitation("**The System & App Protection Override indicator:** while an app that still has Live Activities on is using the override, macOS shows the indicator as a Live Activity and puts it back whenever \(Constants.displayName) hides it. Turn on Hide the System & App Protection Override indicator above (it needs Full Disk Access), or turn Live Activities off for each app under System Settings › Privacy & Security › System & App Protection Override, and the indicator becomes an icon \(Constants.displayName) can hide.")

            limitation("**Wi-Fi, Bluetooth and Sound:** with the Native hiding method, they stay hidden even when you show hidden items. To reach them, turn on Replace Control Center items in the Apple’s Items tab and choose them there.")
        }
        .font(ThawType.body)
        .foregroundStyle(.primary)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// One labeled line. The label is bolded through the string's own
    /// markdown so the whole line stays a single translatable unit.
    private func limitation(_ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: ThawSpacing.base) {
            Text("•")
                .foregroundStyle(ThawInk.supporting)
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

#if DEBUG
    #Preview("Known macOS 27 limitations") {
        VStack(alignment: .leading, spacing: ThawSpacing.gutter) {
            PlatformLimitationsNotice()
            PlatformLimitationsList()
                .frame(width: 420)
        }
        .padding(ThawSpacing.gutter)
    }
#endif
