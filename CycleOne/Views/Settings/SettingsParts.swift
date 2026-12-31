//
//  SettingsParts.swift
//  CycleOne
//

import SwiftUI

extension View {
    /// The look shared by every page under Settings.
    func settingsPage(_ titleKey: String) -> some View {
        scrollContentBackground(.hidden)
            .paperBackground()
            .navigationTitle(L10n[titleKey])
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// A name with its value. The gray iOS uses for values is too light on paper.
struct ValueRow: View {
    let title: String
    let value: String

    init(_ title: String, value: String) {
        self.title = title
        self.value = value
    }

    var body: some View {
        LabeledContent {
            Text(value).foregroundStyle(Palette.inkSoft)
        } label: {
            Text(title).foregroundStyle(Palette.ink)
        }
    }
}

/// Small print under a group of rows. The gray iOS uses there is too light on paper.
struct FooterText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text).foregroundStyle(Palette.inkSoft)
    }
}

struct HeaderText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Palette.inkSoft)
            .textCase(nil)
    }
}

/// Makes a file when it's pressed, hands it to the share sheet, and removes it when that closes.
struct ShareFileButton: View {
    let title: String
    let icon: String
    let id: String
    let make: () throws -> URL
    @State private var file: SharedFile?
    @State private var hasFailed = false

    init(title: String, icon: String, id: String, make: @escaping () throws -> URL) {
        self.title = title
        self.icon = icon
        self.id = id
        self.make = make
        _file = State(initialValue: nil)
        _hasFailed = State(initialValue: false)
    }

    var body: some View {
        Button {
            file = (try? make()).map { SharedFile(urls: [$0]) }
            hasFailed = file == nil
        } label: {
            RowLabel(title: title, icon: icon, tint: Palette.period)
        }
        .accessibilityIdentifier(id)
        .sheet(item: $file, onDismiss: { TemporaryFiles.clear() }, content: { ShareSheet(items: $0.urls) { _ in } })
        .saveFailedAlert($hasFailed) { file = (try? make()).map { SharedFile(urls: [$0]) } }
    }
}

struct SharedFile: Identifiable {
    let urls: [URL]

    var id: [URL] {
        urls
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [URL]
    /// Called with `true` once the files have really gone somewhere, and with `false` when nothing came of it.
    var onEnd: (Bool) -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.completionWithItemsHandler = { [onEnd] _, isCompleted, _, _ in onEnd(isCompleted) }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
