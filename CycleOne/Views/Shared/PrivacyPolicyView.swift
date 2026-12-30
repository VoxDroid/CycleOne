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

    func makeCoordinator() -> LinkOpener {
        LinkOpener()
    }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        if let url, view.url != url {
            view.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
    }

    /// Hands links to the browser, so the page itself stays offline.
    final class LinkOpener: NSObject, WKNavigationDelegate {
        func webView(
            _ webView: WKWebView,
            decidePolicyFor action: WKNavigationAction
        ) async -> WKNavigationActionPolicy {
            guard let url = action.request.url, !url.isFileURL else { return .allow }
            await UIApplication.shared.open(url)
            return .cancel
        }
    }
}
