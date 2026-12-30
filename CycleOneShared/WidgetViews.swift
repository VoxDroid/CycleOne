//
//  WidgetViews.swift
//  CycleOne
//

import SwiftUI
import WidgetKit

nonisolated enum WidgetRefresher {
    static func refresh() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}

nonisolated struct CycleWidgetEntry: TimelineEntry, Equatable {
    let date: Date
    let snapshot: WidgetSnapshot
    let today: WidgetSnapshot.Day?

    /// One entry now and one at each midnight for the coming week.
    static func timeline(from snapshot: WidgetSnapshot, now: Date) -> [CycleWidgetEntry] {
        let today = CalendarDay(now)
        return (0 ..< 7).map { offset in
            let day = today + offset
            return CycleWidgetEntry(
                date: offset == 0 ? now : day.midnight(),
                snapshot: snapshot,
                today: snapshot.day(on: day)
            )
        }
    }

    static let sample = CycleWidgetEntry(date: .now, snapshot: .sample, today: WidgetSnapshot.sample.days.first)
}

nonisolated struct CycleTimelineProvider: TimelineProvider {
    var store = WidgetSnapshotStore.shared

    func placeholder(in context: Context) -> CycleWidgetEntry {
        .sample
    }

    func getSnapshot(in context: Context, completion: @escaping (CycleWidgetEntry) -> Void) {
        completion(context.isPreview ? .sample : entries(now: .now)[0])
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CycleWidgetEntry>) -> Void) {
        completion(Timeline(entries: entries(now: .now), policy: .atEnd))
    }

    func entries(now: Date) -> [CycleWidgetEntry] {
        CycleWidgetEntry.timeline(from: store.read() ?? WidgetSnapshot(), now: now)
    }
}

struct CycleWidgetView: View {
    let entry: CycleWidgetEntry
    let family: WidgetFamily

    var body: some View {
        if let ring = entry.snapshot.ring, let today = entry.today {
            content(ring: ring, today: today)
        } else {
            Text(entry.snapshot.placeholder)
                .font(.footnote)
                .foregroundStyle(Palette.inkSoft)
                .multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private func content(ring: RingModel, today: WidgetSnapshot.Day) -> some View {
        let hidesDetails = entry.snapshot.hidesDetails
        switch family {
        case .accessoryInline:
            Text(hidesDetails ? today.title : today.detail)
        case .accessoryCircular:
            ZStack {
                CycleRing(model: ring, markedOffset: today.offset)
                Text(today.short)
                    .font(.system(size: 15, weight: .semibold))
                    .minimumScaleFactor(0.6)
                    .padding(8)
            }
            .widgetAccentable()
            .privacySensitive()
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(today.title)
                    .font(.headline)
                    .widgetAccentable()
                if !hidesDetails {
                    Text(today.detail)
                        .font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .privacySensitive()
        case .systemMedium:
            HStack(spacing: 20) {
                CycleRing(model: ring, markedOffset: today.offset)
                words(today, hidesDetails: hidesDetails)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        default:
            ZStack {
                CycleRing(model: ring, markedOffset: today.offset)
                words(today, hidesDetails: hidesDetails)
                    .multilineTextAlignment(.center)
                    .padding(26)
            }
        }
    }

    private func words(_ today: WidgetSnapshot.Day, hidesDetails: Bool) -> some View {
        VStack(alignment: family == .systemMedium ? .leading : .center, spacing: 3) {
            Text(today.title)
                .font(.system(family == .systemMedium ? .title2 : .headline, weight: .bold))
                .foregroundStyle(Palette.ink)
            if !hidesDetails {
                Text(today.detail)
                    .font(family == .systemMedium ? .subheadline : .caption2)
                    .foregroundStyle(Palette.inkSoft)
                    .privacySensitive()
            }
        }
        .minimumScaleFactor(0.7)
    }
}
