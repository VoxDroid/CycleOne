//
//  CycleOneWidget.swift
//  CycleOneWidget
//

import SwiftUI
import WidgetKit

@main
struct CycleOneWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "CycleOneWidget", provider: CycleTimelineProvider()) { entry in
            SizedCycleWidgetView(entry: entry)
                .containerBackground(Palette.surface, for: .widget)
        }
        .configurationDisplayName("widget.name")
        .description("widget.description")
        .supportedFamilies([
            .systemSmall, .systemMedium,
            .accessoryCircular, .accessoryRectangular, .accessoryInline,
        ])
    }
}

private struct SizedCycleWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CycleWidgetEntry

    var body: some View {
        CycleWidgetView(entry: entry, family: family)
    }
}

/// Reads what the app left in the shared group. Nothing is worked out here.
private nonisolated struct CycleTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> CycleWidgetEntry {
        .sample
    }

    func getSnapshot(in context: Context, completion: @escaping (CycleWidgetEntry) -> Void) {
        completion(context.isPreview ? .sample : entries()[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CycleWidgetEntry>) -> Void) {
        completion(Timeline(entries: entries(), policy: .atEnd))
    }

    private func entries() -> [CycleWidgetEntry] {
        CycleWidgetEntry.timeline(from: WidgetSnapshotStore.shared.read() ?? WidgetSnapshot(), now: .now)
    }
}
