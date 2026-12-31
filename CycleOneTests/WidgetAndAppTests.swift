//
//  WidgetAndAppTests.swift
//  CycleOneTests
//

import AppIntents
@testable import CycleOne
import LocalAuthentication
import SwiftUI
import UserNotifications
import WidgetKit
import XCTest

@MainActor
final class RingTests: XCTestCase {
    private let ring = RingModel(length: 28, periodLength: 5, fertileStart: 9, fertileEnd: 15, ovulation: 14)

    func testDaysSpreadEvenlyRoundTheRing() {
        XCTAssertEqual(ring.fraction(ofOffset: 0), 0.5 / 28, accuracy: 0.0001)
        XCTAssertEqual(ring.fraction(ofOffset: 13), 13.5 / 28, accuracy: 0.0001)
        XCTAssertEqual(ring.fraction(ofOffset: 40), 27.5 / 28, accuracy: 0.0001)
        for offset in 0 ..< 28 {
            XCTAssertEqual(ring.offset(atFraction: ring.fraction(ofOffset: offset)), offset)
        }
        XCTAssertEqual(ring.offset(atFraction: 1), 27)
    }

    func testEveryDayIsDrawnOnce() {
        XCTAssertEqual(ring.periodDays, 0 ... 4)
        XCTAssertEqual(ring.fertileDays, 9 ... 15)
        XCTAssertEqual(ring.plainDays, Array(5 ... 8) + Array(16 ... 27))
        let hidden = RingModel(length: 28, periodLength: 5)
        XCTAssertNil(hidden.fertileDays)
        XCTAssertEqual(hidden.plainDays.count, 23)
    }

    func testShortCyclesDoNotOverlap() {
        let short = RingModel(length: 15, periodLength: 6, fertileStart: 1, fertileEnd: 20, ovulation: 6)
        XCTAssertEqual(short.fertileDays, 6 ... 14)
        XCTAssertNil(RingModel(length: 9, periodLength: 9, fertileStart: 2, fertileEnd: 8).fertileDays)
        XCTAssertEqual(RingModel(length: 3, periodLength: 9).periodDays, 0 ... 2)
        XCTAssertEqual(RingModel(length: 3, periodLength: 0).periodDays, 0 ... 0)
    }

    /// The old band was thicker on one side, which made the whole ring look crooked.
    func testTheFertileBandIsTheSameOnBothSides() {
        for progress in stride(from: 0.0, through: 0.5, by: 0.1) {
            XCTAssertEqual(
                RingStyle.fertileHalfWidth(progress),
                RingStyle.fertileHalfWidth(1 - progress),
                accuracy: 0.0001
            )
        }
        XCTAssertGreaterThan(RingStyle.fertileHalfWidth(0.5), RingStyle.fertileHalfWidth(0))
        XCTAssertGreaterThan(RingStyle.periodHalfWidth(0), RingStyle.periodHalfWidth(1))
    }

    func testTheBandStaysInsideItsSquare() {
        let square = CGRect(x: 0, y: 0, width: 200, height: 200)
        let path = RibbonShape(from: 0, to: 1, halfWidth: { _ in 5 }).path(in: square)
        XCTAssertTrue(square.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingRect))
        XCTAssertEqual(path.boundingRect.width, (RingStyle.radius + 5) * 4, accuracy: 0.1)
    }
}

@MainActor
final class WidgetTests: XCTestCase {
    private let today = CalendarDay(year: 2026, month: 6, day: 15)

    private var snapshot: WidgetSnapshot {
        WidgetSnapshot(
            ring: RingModel(length: 28, periodLength: 5),
            days: (0 ..< 3).map {
                WidgetSnapshot.Day(day: today + $0, title: "Day \($0)", detail: "Soon", short: "\($0)", offset: $0)
            },
            placeholder: "Open the app"
        )
    }

    func testTheTimelineChangesAtMidnight() {
        let now = today.midnight().addingTimeInterval(3600)
        let entries = CycleWidgetEntry.timeline(from: snapshot, now: now)
        XCTAssertEqual(entries.count, 7)
        XCTAssertEqual(entries[0].date, now)
        XCTAssertEqual(entries[1].date, (today + 1).midnight())
        XCTAssertEqual(entries.map { $0.today?.title }, ["Day 0", "Day 1", "Day 2", nil, nil, nil, nil])
    }

    func testWhatIOSIsHanded() {
        let store = WidgetSnapshotStore(suiteName: "widget-" + UUID().uuidString)
        let now = today.midnight().addingTimeInterval(7200)
        let source = CycleTimelineSource(store: store) { now }
        XCTAssertEqual(source.entries().map(\.snapshot), Array(repeating: WidgetSnapshot(), count: 7))
        store.write(snapshot)
        XCTAssertEqual(source.entry(isPreview: false).today?.title, "Day 0")
        XCTAssertEqual(source.entry(isPreview: false).date, now)
        XCTAssertEqual(source.entry(isPreview: true).snapshot, .sample)
        XCTAssertEqual(source.timeline().entries, source.entries())
        XCTAssertLessThan(abs(CycleTimelineSource().now().timeIntervalSinceNow), 5)
    }

    func testTheSharedStore() {
        let store = WidgetSnapshotStore(suiteName: "widget-" + UUID().uuidString)
        XCTAssertNil(store.read())
        store.write(snapshot)
        XCTAssertEqual(store.read(), snapshot)
        store.write(snapshot)
        XCTAssertEqual(store.read(), snapshot)
    }

    private func picture(_ entry: CycleWidgetEntry, _ family: WidgetFamily) throws -> UIImage {
        let view = CycleWidgetView(entry: entry, family: family)
            .frame(width: family == .systemMedium ? 300 : 140, height: 140)
            .background(Color.white)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        let image = try XCTUnwrap(renderer.uiImage)
        let attachment = XCTAttachment(image: image)
        attachment.name = "widget-\(family)"
        attachment.lifetime = .keepAlways
        add(attachment)
        return image
    }

    func testEverySizeDrawsSomethingOfItsOwn() throws {
        let families: [WidgetFamily] = [
            .systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline,
        ]
        let pictures = try families.map { try picture(.sample, $0).pngData() }
        XCTAssertEqual(Set(pictures).count, families.count)
        // Without words for the day, the line on the lock screen names the day.
        let day = try XCTUnwrap(snapshot.days.first)
        let entry = CycleWidgetEntry(date: .now, snapshot: snapshot, today: day)
        XCTAssertNotEqual(try picture(entry, .accessoryInline).pngData(), pictures[4])
    }

    func testHiddenDetailsAreNotDrawn() throws {
        var hidden = snapshot
        hidden.hidesDetails = true
        for family in [WidgetFamily.systemSmall, .systemMedium, .accessoryRectangular, .accessoryInline] {
            let shown = CycleWidgetEntry(date: .now, snapshot: snapshot, today: snapshot.days[0])
            let discreet = CycleWidgetEntry(date: .now, snapshot: hidden, today: hidden.days[0])
            XCTAssertNotEqual(
                try picture(shown, family).pngData(),
                try picture(discreet, family).pngData(),
                "\(family)"
            )
        }
    }

    func testTheLayoutFollowsTheSizeFromIOS() {
        let entry = CycleWidgetEntry(date: .now, snapshot: snapshot, today: nil)
        XCTAssertNotNil(ImageRenderer(content: SizedCycleWidgetView(entry: entry)).uiImage)
    }

    /// With details hidden, VoiceOver must not read out what the eye can't see.
    func testHiddenDetailsAreNotSpoken() {
        func spoken(hidden: Bool, detail: String = "Soon") -> String {
            var snapshot = WidgetSnapshot(ringLabel: "Your cycle")
            snapshot.hidesDetails = hidden
            let day = WidgetSnapshot.Day(day: today, title: "Day 3", detail: detail, short: "3", offset: 2)
            return CycleWidgetView(
                entry: CycleWidgetEntry(date: .now, snapshot: snapshot, today: day), family: .systemSmall
            ).spokenText(day)
        }
        XCTAssertEqual(spoken(hidden: false), "Day 3, Soon")
        XCTAssertEqual(spoken(hidden: false, detail: ""), "Day 3")
        XCTAssertEqual(spoken(hidden: true), "Your cycle")
    }

    func testWithoutDataTheWidgetSaysWhatToDo() throws {
        var empty = snapshot
        empty.ring = nil
        let entry = CycleWidgetEntry(date: .now, snapshot: empty, today: empty.days[0])
        let blank = CycleWidgetEntry(date: .now, snapshot: WidgetSnapshot(), today: nil)
        XCTAssertNotEqual(
            try picture(entry, .systemSmall).pngData(),
            try picture(blank, .systemSmall).pngData()
        )
    }
}

@MainActor
final class IntentTests: XCTestCase {
    private var world = TestWorld()

    override func setUp() async throws {
        world = TestWorld()
    }

    func testLoggingBySiriKeepsTheFlowAlreadyThere() {
        XCTAssertEqual(LogPeriodIntent.logPeriod(in: world.store), "Today is marked as a period day.")
        XCTAssertEqual(world.store.today, .today)
        XCTAssertEqual(world.store.entry(on: .today).flow, .medium)

        var entry = world.store.entry(on: .today)
        entry.flow = .heavy
        world.store.save(entry)
        _ = LogPeriodIntent.logPeriod(in: world.store)
        XCTAssertEqual(world.store.entry(on: .today).flow, .heavy)
    }

    func testAskingForTheNextPeriod() {
        XCTAssertTrue(NextPeriodIntent.answer(from: world.store).hasPrefix("There's no estimate yet."))
        _ = LogPeriodIntent.logPeriod(in: world.store)
        let range = CalendarDay.today + 24 ... CalendarDay.today + 32
        XCTAssertEqual(
            NextPeriodIntent.answer(from: world.store),
            "Your next period is likely to start around \(range.text)."
        )
        world.settings.usesAppLock = true
        XCTAssertEqual(NextPeriodIntent.answer(from: world.store), "CycleOne is locked. Open the app to see this.")
    }

    func testALatePeriodIsNotGivenANewDate() {
        let now = CalendarDay.today
        world.store.setPeriodDays([now - 40], in: [now - 40])
        XCTAssertEqual(
            NextPeriodIntent.answer(from: world.store),
            "Your period was expected around \((now - 12).shortText) and hasn't been logged yet."
        )
    }

    /// Siri said a period was logged even when it couldn't be.
    func testSiriDoesNotClaimWhatFailed() {
        let broken = TestWorld(isBroken: true)
        XCTAssertEqual(LogPeriodIntent.logPeriod(in: broken.store), L10n["common.save_failed"])
        XCTAssertNil(broken.store.trouble)
    }

    func testShortcutsWorkOnTheRealStore() async throws {
        _ = try await NextPeriodIntent().perform()
        _ = try await LogPeriodIntent().perform()
        XCTAssertTrue(AppServices.shared.store.entry(on: .today).flow.isBleeding)
        XCTAssertEqual(CycleShortcuts.appShortcuts.count, 2)
    }
}

@MainActor
final class AppDelegateTests: XCTestCase {
    func testRemindersShowWhileTheAppIsOpen() {
        let delegate = AppDelegate()
        XCTAssertTrue(delegate.application(.shared, didFinishLaunchingWithOptions: nil))
        XCTAssertTrue(UNUserNotificationCenter.current().delegate === delegate)

        // iOS has no public way to make a notification, and the answer doesn't depend on it.
        let notification = unsafeBitCast(NSObject(), to: UNNotification.self)
        var options: UNNotificationPresentationOptions = []
        delegate.userNotificationCenter(.current(), willPresent: notification) { options = $0 }
        XCTAssertEqual(options, [.banner, .sound])
        UNUserNotificationCenter.current().delegate = UIApplication.shared.delegate as? AppDelegate
    }
}
