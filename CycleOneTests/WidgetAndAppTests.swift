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
        XCTAssertEqual(ring.fraction(ofOffset: 40), 1)
        for offset in 0 ..< 28 {
            XCTAssertEqual(ring.offset(atFraction: ring.fraction(ofOffset: offset)), offset)
        }
        XCTAssertEqual(ring.offset(atFraction: 1), 27)
    }

    func testTheLineIsThickestAtOvulation() {
        let peak = 14.5 / 28
        XCTAssertEqual(ring.trackHalfWidth(at: peak), RingStyle.swell, accuracy: 0.001)
        XCTAssertGreaterThan(ring.trackHalfWidth(at: 11.0 / 28), RingStyle.thin)
        XCTAssertEqual(ring.trackHalfWidth(at: 0.05), RingStyle.thin)
        XCTAssertEqual(ring.trackHalfWidth(at: 0.9), RingStyle.thin)
        XCTAssertEqual(RingModel(length: 28, periodLength: 5).trackHalfWidth(at: peak), RingStyle.thin)
    }

    func testThePeriodThinsOutTowardItsEnd() {
        XCTAssertEqual(ring.periodHalfWidth(at: 0), RingStyle.thick)
        XCTAssertEqual(ring.periodHalfWidth(at: ring.periodEndFraction), RingStyle.thin, accuracy: 0.001)
        XCTAssertEqual(RingModel(length: 3, periodLength: 9).periodEndFraction, 1)
    }

    func testTheMarkerSitsOnTheLine() {
        XCTAssertEqual(ring.markerRadius(at: 0), RingStyle.outerRadius - RingStyle.thick)
        XCTAssertEqual(ring.markerRadius(at: 0.95), RingStyle.outerRadius - RingStyle.thin)
    }

    func testTheBandStaysInsideItsSquare() {
        let square = CGRect(x: 0, y: 0, width: 200, height: 200)
        let path = RibbonShape(from: 0, to: 1, halfWidth: { _ in RingStyle.thick }).path(in: square)
        XCTAssertTrue(square.insetBy(dx: -0.01, dy: -0.01).contains(path.boundingRect))
        XCTAssertEqual(path.boundingRect.width, RingStyle.outerRadius * 4, accuracy: 0.1)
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
            "Your next period is likely to start \(range.text)."
        )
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

/// What the root screen does when something is wrong, which a UI test can't bring about.
@MainActor
final class RootViewTests: XCTestCase {
    private final class Owner: DeviceOwnerAuthenticating {
        var isRecognized = false
        private(set) var timesAsked = 0

        func canEvaluatePolicy(_ policy: LAPolicy, error: NSErrorPointer) -> Bool {
            true
        }

        func evaluatePolicy(_ policy: LAPolicy, localizedReason: String) async throws -> Bool {
            timesAsked += 1
            return isRecognized
        }
    }

    private var world = TestWorld()
    private var window: UIWindow?

    override func setUp() async throws {
        world = TestWorld()
        world.settings.hasSeenOnboarding = true
    }

    override func tearDown() async throws {
        window?.isHidden = true
        window = nil
    }

    private func show(state: PersistenceController.State = .ready, lock: AppLock? = nil) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: RootView(storeState: state)
                .environmentObject(world.store)
                .environmentObject(world.settings)
                .environmentObject(ThemeManager(defaults: world.defaults))
                .environmentObject(lock ?? AppLock(isLocked: false))
                .environment(\.scenePhase, .active)
        )
        window.makeKeyAndVisible()
        self.window = window
    }

    /// What a screen looks like after it has settled.
    private func picture(of view: some View) throws -> Data {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: view.environmentObject(world.store).environmentObject(world.settings)
        )
        window.makeKeyAndVisible()
        self.window = window
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        window.isHidden = true
        return try XCTUnwrap(image.pngData())
    }

    func testRestoringAppearsOnceAFileIsPicked() throws {
        let model = BackupModel()
        let before = try picture(of: BackupView(model: model))
        try model.receive(.success(ExportService.write("anything", name: "CycleOneTests.txt")))
        XCTAssertNotEqual(try picture(of: BackupView(model: model)), before)
    }

    func testRefusedNotificationsAreExplained() throws {
        XCTAssertNotEqual(
            try picture(of: ReminderSettingsView(isDenied: true)),
            try picture(of: ReminderSettingsView())
        )
    }

    private func wait(until condition: @escaping () -> Bool) {
        let done = expectation(for: NSPredicate { _, _ in condition() }, evaluatedWith: nil)
        wait(for: [done], timeout: 10)
    }

    func testAProblemWithTheStoreIsSaidOutLoud() throws {
        for state in [
            PersistenceController.State.startedFresh(keptAt: URL(fileURLWithPath: "/kept")),
            .unavailable("Disk says no"),
        ] {
            try show(state: state)
            wait { self.window?.rootViewController?.presentedViewController != nil }
            window?.isHidden = true
        }
    }

    func testAFailedSaveIsSaidOutLoud() throws {
        try show()
        XCTAssertNil(window?.rootViewController?.presentedViewController)
        world.store.saveFailed = true
        wait { self.window?.rootViewController?.presentedViewController is UIAlertController }
    }

    func testTheLockScreenAsksForTheOwnerRightAway() throws {
        world.settings.usesAppLock = true
        let owner = Owner()
        let lock = AppLock(isLocked: true) { owner }
        try show(lock: lock)
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        XCTAssertTrue(lock.isLocked)

        window?.isHidden = true
        owner.isRecognized = true
        try show(lock: lock)
        wait { !lock.isLocked }
    }

    /// Locking happens in the background, where iOS won't ask. The question has to wait until the app is back,
    /// and it shouldn't come up again when someone cancels it.
    func testTheLockScreenAsksOncePerVisit() throws {
        let owner = Owner()
        let lock = AppLock(isLocked: true) { owner }
        func screen(_ phase: ScenePhase) -> some View {
            LockView().environmentObject(lock).environment(\.scenePhase, phase)
        }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let host = UIHostingController(rootView: screen(.background))
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        self.window = window

        var asked: [Int] = []
        for phase in [ScenePhase.background, .active, .inactive, .active, .background, .active] {
            host.rootView = screen(phase)
            RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            asked.append(owner.timesAsked)
        }
        XCTAssertEqual(asked, [0, 1, 1, 1, 1, 2])
    }
}

/// The state UI tests start from.
@MainActor
final class UITestSetupTests: XCTestCase {
    private var world = TestWorld()

    override func setUp() async throws {
        world = TestWorld()
    }

    private func prepare(_ arguments: String...) {
        UITestSetup.prepare(arguments: arguments, defaults: world.defaults, context: world.persistence.context)
    }

    func testNothingHappensOnAnOrdinaryLaunch() {
        world.repository.save(DayEntry(day: TestWorld.today, flow: .light))
        prepare("/path/to/app")
        XCTAssertEqual(world.repository.entries().count, 1)
    }

    func testTheSampleLogIsRealistic() {
        prepare("-ui-testing", "-ui-testing-language", "ja", "-ui-testing-theme", "Dark", "-ui-testing-all-sections")
        let entries = world.repository.entries()
        let cycles = CycleEngine.cycles(from: entries.values.map(\.observation))
        XCTAssertEqual(cycles.compactMap(\.length), [29, 28, 31, 27, 29, 30])
        XCTAssertEqual(cycles.last?.start, .today - 11)
        XCTAssertEqual(world.repository.medications(), [UITestSetup.sampleMedication])
        XCTAssertEqual(world.defaults.string(forKey: AppLanguage.storageKey), "ja")
        XCTAssertEqual(world.defaults.string(forKey: ThemeManager.themeKey), "Dark")
        XCTAssertEqual(AppSettings(defaults: world.defaults).visibleSections, Set(LogSection.allCases))
        XCTAssertTrue(AppSettings(defaults: world.defaults).hasSeenOnboarding)
    }

    func testTheUnusualLogBringsUpEveryKindOfNoteButOne() {
        prepare("-ui-testing", "-ui-testing-unusual")
        let entries = world.repository.entries()
        let cycles = CycleEngine.cycles(from: entries.values.map(\.observation))
        XCTAssertEqual(cycles.compactMap(\.length), [19, 38, 20, 40, 19, 37])
        let notes = HealthNote.notes(for: cycles, entries: entries, today: .today)
        XCTAssertEqual(notes, [
            .shortCycles(count: 3), .longCycles(count: 3), .variableCycles(difference: 21),
            .longPeriods(count: 6), .bleedingBetweenPeriods(count: 6), .severePain(days: 3),
        ])
    }

    func testEmptyWelcomeAndLockedStarts() {
        prepare("-ui-testing", "-ui-testing-empty", "-ui-testing-locked", "-ui-testing-language")
        XCTAssertTrue(world.repository.entries().isEmpty)
        XCTAssertTrue(AppSettings(defaults: world.defaults).usesAppLock)
        XCTAssertEqual(world.defaults.string(forKey: AppLanguage.storageKey), "en")
        prepare("-ui-testing", "-ui-testing-welcome")
        XCTAssertFalse(AppSettings(defaults: world.defaults).hasSeenOnboarding)
        XCTAssertTrue(world.repository.medications().isEmpty)
    }
}
