//
//  WidgetViews.swift
//  CycleOneShared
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

/// Reads what the app left in the shared group. Nothing is worked out here, and the widget target only
/// hands iOS what this returns.
nonisolated struct CycleTimelineSource: Sendable {
    var store = WidgetSnapshotStore.shared
    var now: @Sendable () -> Date = { .now }

    func entries() -> [CycleWidgetEntry] {
        CycleWidgetEntry.timeline(from: store.read() ?? WidgetSnapshot(), now: now())
    }

    func entry(isPreview: Bool) -> CycleWidgetEntry {
        isPreview ? .sample : entries()[0]
    }

    func timeline() -> Timeline<CycleWidgetEntry> {
        Timeline(entries: entries(), policy: .atEnd)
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
                .privacySensitive()
        }
    }

    @ViewBuilder
    private func content(ring: RingModel, today: WidgetSnapshot.Day) -> some View {
        let hidesDetails = entry.snapshot.hidesDetails
        switch family {
        case .accessoryInline:
            // This place takes one line of text and no drawing. With the words hidden, only the name is left.
            Text(hidesDetails ? "CycleOne" : inlineText(today))
                .privacySensitive()
        case .accessoryCircular:
            ZStack {
                CycleRing(model: ring, markedOffset: today.offset, isCompact: true)
                if !hidesDetails {
                    Text(today.short)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .minimumScaleFactor(0.6)
                        .padding(8)
                }
            }
            .widgetAccentable()
            .privacySensitive()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenText(today))
        case .accessoryRectangular:
            HStack(spacing: 8) {
                CycleRing(model: ring, markedOffset: today.offset, isCompact: true)
                    .widgetAccentable()
                if !hidesDetails {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(today.title)
                            .font(.headline)
                        Text(today.detail)
                            .font(.caption)
                    }
                    .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .privacySensitive()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenText(today))
        default:
            homeScreen(ring: ring, today: today)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spokenText(today))
        }
    }

    @ViewBuilder
    private func homeScreen(ring: RingModel, today: WidgetSnapshot.Day) -> some View {
        let hidesDetails = entry.snapshot.hidesDetails
        if family == .systemMedium {
            HStack(spacing: 20) {
                CycleRing(model: ring, markedOffset: today.offset)
                if !hidesDetails {
                    words(today)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            ZStack {
                CycleRing(model: ring, markedOffset: today.offset)
                if !hidesDetails {
                    words(today)
                        .multilineTextAlignment(.center)
                        .padding(26)
                }
            }
        }
    }

    private func inlineText(_ today: WidgetSnapshot.Day) -> String {
        today.detail.isEmpty ? today.title : today.detail
    }

    func spokenText(_ today: WidgetSnapshot.Day) -> String {
        entry.snapshot.hidesDetails
            ? entry.snapshot.ringLabel
            : [today.title, today.detail].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    private func words(_ today: WidgetSnapshot.Day) -> some View {
        VStack(alignment: family == .systemMedium ? .leading : .center, spacing: 3) {
            Text(today.title)
                .font(.system(family == .systemMedium ? .title2 : .headline, design: .rounded, weight: .bold))
                .foregroundStyle(Palette.ink)
            if !today.detail.isEmpty {
                Text(today.detail)
                    .font(family == .systemMedium ? .subheadline : .caption2)
                    .foregroundStyle(Palette.inkSoft)
            }
        }
        .minimumScaleFactor(0.7)
        .privacySensitive()
    }
}

/// Picks the layout for the size iOS asks for.
struct SizedCycleWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CycleWidgetEntry

    var body: some View {
        CycleWidgetView(entry: entry, family: family)
    }
}
