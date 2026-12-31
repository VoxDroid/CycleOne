//
//  RootViewTests.swift
//  CycleOneTests
//

@testable import CycleOne
import LocalAuthentication
import SwiftUI
import UserNotifications
import XCTest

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
        try model.receive(.success(TemporaryFiles.write(Data("anything".utf8), name: "CycleOneTests.txt")))
        XCTAssertNotEqual(try picture(of: BackupView(model: model)), before)
    }

    func testReadingAnImportShows() throws {
        XCTAssertNotEqual(
            try picture(of: ImportView(model: ImportModel(isReading: true))),
            try picture(of: ImportView(model: ImportModel()))
        )
    }

    func testMarksThatADayCanHave() throws {
        let today = TestWorld.today
        func grid() throws -> Data {
            try picture(of: MonthGrid(
                month: CalendarMonth(containing: today),
                today: today,
                selected: nil,
                mark: { DayMark(day: $0, store: self.world.store) },
                isEnabled: { _ in true },
                onTap: { _ in }
            ))
        }
        func nextMonth() throws -> Data {
            try picture(of: SmallMonth(month: CalendarMonth(containing: today + 30), store: world.store))
        }
        let (before, empty) = try (grid(), nextMonth())
        world.log(daysAgo: 3) { $0.flow = .spotting }
        XCTAssertNotEqual(try grid(), before)
        world.logPeriods(startingDaysAgo: [58, 30])
        XCTAssertNotEqual(try nextMonth(), empty, "The coming period shows")
    }

    func testMedicationTakenOnADayShows() throws {
        let iron = MedicationItem(id: UUID(), name: "Iron")
        world.store.saveMedication(iron)
        let before = try picture(of: DaySummary(day: TestWorld.today) {})
        world.store.toggleTaken(iron, on: TestWorld.today)
        XCTAssertNotEqual(try picture(of: DaySummary(day: TestWorld.today) {}), before)
    }

    /// Someone who left the calendar open overnight looks at the new day in the morning.
    func testTheCalendarMovesAlongAtMidnight() throws {
        let store = CycleStore(
            context: world.persistence.context,
            settings: world.settings,
            notifications: NotificationService(center: world.center),
            snapshots: world.snapshots
        )
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: CalendarView().environmentObject(store).environmentObject(world.settings)
        )
        window.makeKeyAndVisible()
        self.window = window
        // Under the month, where it says which day is picked and what's in it.
        func lowerHalf() -> Data? {
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            let half = CGRect(x: 0, y: window.bounds.midY, width: window.bounds.width, height: window.bounds.midY)
            return UIGraphicsImageRenderer(bounds: half).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }.pngData()
        }
        let before = lowerHalf()
        store.refreshToday(.today + 1)
        XCTAssertNotEqual(lowerHalf(), before)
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
        RunLoop.main.run(until: Date().addingTimeInterval(0.5))
        XCTAssertNil(window?.rootViewController?.presentedViewController)
        world.breakStorage()
        world.store.change(TestWorld.today) { $0.pain = 1 }
        wait { self.window?.rootViewController?.presentedViewController is UIAlertController }
    }

    /// The log couldn't be read before there was anything on screen to say so.
    func testAProblemFromBeforeTheFirstPictureIsSaidToo() throws {
        world.breakStorage()
        world.store.change(TestWorld.today) { $0.pain = 1 }
        try show()
        wait { self.window?.rootViewController?.presentedViewController is UIAlertController }
    }

    func testTheLockScreenAsksForTheOwnerRightAway() throws {
        world.settings.usesAppLock = true
        let owner = Owner()
        let lock = AppLock(isLocked: true) { owner }
        try show(lock: lock)
        wait { owner.timesAsked == 1 }
        XCTAssertTrue(lock.isLocked)

        window?.isHidden = true
        lock.lock()
        owner.isRecognized = true
        try show(lock: lock)
        wait { !lock.isLocked }
    }

    /// The cover is a window above everything, because one inside the app would sit under open sheets.
    func testTheShieldCoversSheetsAndGoesAway() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let shield = PrivacyShield()
        let lock = AppLock(isLocked: true) { Owner() }
        func update(_ isShown: Bool, in scene: UIWindowScene?) {
            shield.update(isShown: isShown, style: .dark, in: scene) { ShieldView(lock: lock, tint: .red) }
        }
        update(false, in: scene)
        XCTAssertNil(shield.window, "Nothing is made for people who don't use the lock")
        update(true, in: nil)
        XCTAssertNil(shield.window)
        update(true, in: scene)
        let window = try XCTUnwrap(shield.window)
        XCTAssertFalse(window.isHidden)
        XCTAssertGreaterThan(window.windowLevel, .alert)
        XCTAssertEqual(window.overrideUserInterfaceStyle, .dark)
        update(false, in: scene)
        XCTAssertTrue(window.isHidden)
        update(true, in: scene)
        XCTAssertTrue(shield.window === window)
        update(false, in: scene)
    }

    func testOldDatabasesCanBeRemoved() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("CycleOne-kept-1")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        XCTAssertNotEqual(
            try picture(of: KeptDatabasesView(folders: [folder])),
            try picture(of: KeptDatabasesView(folders: []))
        )
    }
}
