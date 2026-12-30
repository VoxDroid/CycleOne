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
