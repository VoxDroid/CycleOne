//
//  PrivacyShield.swift
//  CycleOne
//

import SwiftUI
import UIKit

/// Covers everything while the app is locked or in the background, in a window of its own.
///
/// A cover inside the app's own window would sit under every open sheet, and taking the screens away instead
/// would throw out what someone was typing.
final class PrivacyShield {
    private(set) var window: UIWindow?

    func update(isShown: Bool, style: UIUserInterfaceStyle, in scene: UIWindowScene?, content: () -> some View) {
        if window == nil, isShown, let scene {
            let host = UIHostingController(rootView: content())
            host.view.accessibilityViewIsModal = true
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert + 1
            window.rootViewController = host
            // The app's own screens are in another window, so VoiceOver has to be kept to this one.
            window.accessibilityViewIsModal = true
            self.window = window
        }
        window?.overrideUserInterfaceStyle = style
        window?.isHidden = !isShown
        if isShown { KeyboardCloser.close() }
    }
}

/// What the shield shows: the way in while the app is locked, and otherwise only paper for the app switcher.
struct ShieldView: View {
    @ObservedObject var lock: AppLock
    let tint: Color

    var body: some View {
        VStack(spacing: 28) {
            CycleRing(model: RingModel(length: 28, periodLength: 6), markedOffset: 0)
                .frame(width: 140, height: 140)
            if lock.isLocked {
                Button(L10n["lock.unlock"]) { Task { await lock.unlock() } }
                    .buttonStyle(FilledButtonStyle())
                    .frame(maxWidth: 240)
                    .accessibilityIdentifier("Lock_Unlock")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.paper.ignoresSafeArea())
        .tint(tint)
    }
}

/// Tells which window scene a view ended up in. An iPad can show the app in several.
struct SceneFinder: UIViewRepresentable {
    let found: (UIWindowScene?) -> Void

    func makeUIView(context: Context) -> Probe {
        Probe(found: found)
    }

    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {
        private let found: (UIWindowScene?) -> Void

        init(found: @escaping (UIWindowScene?) -> Void) {
            self.found = found
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            nil
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            found(window?.windowScene)
        }
    }
}
