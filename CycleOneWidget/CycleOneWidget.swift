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

/// Only passes on what `CycleTimelineSource` says, which is tested with the app.
private nonisolated struct CycleTimelineProvider: TimelineProvider {
    private let source = CycleTimelineSource()

    func placeholder(in context: Context) -> CycleWidgetEntry {
        .sample
    }

    func getSnapshot(in context: Context, completion: @escaping (CycleWidgetEntry) -> Void) {
        completion(source.entry(isPreview: context.isPreview))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CycleWidgetEntry>) -> Void) {
        completion(source.timeline())
    }
}
