//
//  PrivacyPolicyView.swift
//  CycleOne
//

import SwiftUI
import WebKit

struct PrivacyPolicyView: View {
    var body: some View {
        PolicyPage(url: Self.url())
            .settingsPage("settings.privacy_policy")
            .accessibilityIdentifier("PrivacyPolicyRoot")
    }

    /// The policy in the picked language, or the one that matches the phone.
    static func url(language: AppLanguage = .currentSelection()) -> URL? {
        language.localizedResourceURL(forResource: "PrivacyPolicy", withExtension: "html")
    }
}

/// Shows a page that ships inside the app. It never loads anything from the network.
struct PolicyPage: UIViewRepresentable {
    let url: URL?

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        if let url, view.url != url {
            view.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }
}
