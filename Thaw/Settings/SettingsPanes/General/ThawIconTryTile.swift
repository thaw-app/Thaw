//
//  ThawIconTryTile.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit
import SwiftUI
import ThawUI

/// The Thaw icon to try gestures on. It names what a gesture would do and never acts on the menu bar.
struct ThawIconTryTile: View {
    @Environment(AppState.self) private var appState
    let imageSet: ControlItemImageSet
    let gestures: [ThawIconGesture]
    let result: (gesture: ThawIconGesture, action: ThawIconGestureAction)?
    let onTry: (ThawIconGesture) -> Void

    @State private var isPressed = false

    var body: some View {
        HStack(spacing: ThawSpacing.inset) {
            icon
            VStack(alignment: .leading, spacing: ThawSpacing.hairline) {
                Text(result?.gesture.title ?? "Try it")
                    .font(ThawType.label)
                Text(result?.action.sentence ?? "Click, double-click, Option-click or right-click the icon. Nothing changes in the menu bar.")
                    .font(ThawType.sublabel)
                    .foregroundStyle(ThawInk.supporting)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Constants.displayName) icon to try gestures on"))
        .accessibilityValue(result.map { Text($0.action.sentence) } ?? Text(verbatim: ""))
        .accessibilityHint(Text("Each action says what that gesture does. Nothing changes in the menu bar."))
        .accessibilityActions {
            // SwiftUI lists these actions last first, so they go in reversed to read from Click down.
            ForEach(gestures.reversed()) { gesture in
                Button {
                    onTry(gesture)
                } label: {
                    Text(gesture.title)
                }
            }
        }
    }

    private var icon: some View {
        RoundedRectangle(cornerRadius: ThawRadius.row, style: .continuous)
            .fill(isPressed ? AnyShapeStyle(.fill.secondary) : AnyShapeStyle(.fill.tertiary))
            .overlay {
                imageSet.settingsImage(for: appState)
            }
            .frame(width: 40, height: 26)
            .overlay {
                ThawIconPressReader(gestures: gestures, onPress: { isPressed = $0 }, onGesture: onTry)
            }
    }
}

private struct ThawIconPressReader: NSViewRepresentable {
    let gestures: [ThawIconGesture]
    let onPress: (Bool) -> Void
    let onGesture: (ThawIconGesture) -> Void

    func makeNSView(context: Context) -> ThawIconPressView {
        ThawIconPressView()
    }

    func updateNSView(_ view: ThawIconPressView, context: Context) {
        view.gestures = gestures
        view.onPress = onPress
        view.onGesture = onGesture
    }
}

/// Reads presses on the tile the way the menu bar reads them on the real icon.
final class ThawIconPressView: NSView {
    /// The gestures Space or Return offers from the keyboard.
    var gestures: [ThawIconGesture] = []
    var onPress: (Bool) -> Void = { _ in /* Set by the representable. */ }
    var onGesture: (ThawIconGesture) -> Void = { _ in /* Set by the representable. */ }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    /// The tile around it is the accessibility element, with an action for each gesture.
    override func isAccessibilityElement() -> Bool {
        false
    }

    override func mouseDown(with event: NSEvent) {
        onPress(true)
        onGesture(ThawIconGesture.press(clickCount: event.clickCount, modifiers: event.modifierFlags))
    }

    override func mouseUp(with event: NSEvent) {
        onPress(false)
    }

    override func rightMouseDown(with event: NSEvent) {
        onPress(true)
        onGesture(.rightClick)
    }

    override func rightMouseUp(with event: NSEvent) {
        onPress(false)
    }

    // MARK: Keyboard

    /// A keyboard stop when Keyboard navigation is on, as buttons are, so a click alone draws no focus ring.
    override var acceptsFirstResponder: Bool {
        NSApp.isFullKeyboardAccessEnabled
    }

    override var canBecomeKeyView: Bool {
        acceptsFirstResponder
    }

    override var focusRingMaskBounds: NSRect {
        bounds
    }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: ThawRadius.row, yRadius: ThawRadius.row).fill()
    }

    /// Space or Return lists the gestures, since a keyboard can't make them on the icon.
    override func keyDown(with event: NSEvent) {
        guard [Self.spaceKey, Self.returnKey, Self.enterKey].contains(event.keyCode), !gestures.isEmpty else {
            return super.keyDown(with: event)
        }
        gestureMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.minY - 4), in: self)
    }

    func gestureMenu() -> NSMenu {
        let menu = NSMenu()
        for gesture in gestures {
            let item = NSMenuItem(title: String(localized: gesture.title), action: #selector(tryGesture(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = gesture
            menu.addItem(item)
        }
        return menu
    }

    @objc private func tryGesture(_ item: NSMenuItem) {
        guard let gesture = item.representedObject as? ThawIconGesture else { return }
        onGesture(gesture)
    }

    private static let returnKey: UInt16 = 36
    private static let spaceKey: UInt16 = 49
    private static let enterKey: UInt16 = 76
}

#if DEBUG
    #Preview("Try it") {
        GeneralSettingsPreview { appState in
            ThawIconTryTile(
                imageSet: appState.settings.general.thawIcon,
                gestures: ThawIconGesture.allCases,
                result: (.doubleClick, .showAlwaysHidden),
                onTry: { _ in /* The canvas only draws it. */ }
            )
        }
    }
#endif
